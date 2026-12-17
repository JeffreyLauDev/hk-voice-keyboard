# 包住 mlx-qwen3-asr server:
#  1) 所有輸出簡體 -> 香港繁體 (OpenCC s2hk)
#  2) 加 WS /v1/audio/stream (Diction 串流協議): binary PCM16 16k in, {"action":"done"} -> {"text":...}
import sys, dataclasses, asyncio, json, subprocess, time
import numpy as np
from opencc import OpenCC
import kbfuzzy, kbvocab, kbnum
import mlx_qwen3_asr.server as srv
from mlx_qwen3_asr.transcribe import TranscriptionResult

cc = OpenCC("s2hk")
_orig = srv._openai_format_response
def _tc(result, fmt):
    if isinstance(result, TranscriptionResult):
        segs = result.segments
        if segs:
            segs = [dict(x, text=cc.convert(x["text"])) if isinstance(x, dict) and "text" in x else x for x in segs]
        result = dataclasses.replace(result, text=cc.convert(result.text), segments=segs)
    return _orig(result, fmt)
srv._openai_format_response = _tc

LANGS = {"en": "English", "zh": "Chinese", "yue": "Cantonese", "ja": "Japanese", "ko": "Korean"}
def _ctx():
    import os
    try:
        ws = [l.strip() for l in open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "glossary.txt"), encoding="utf-8") if l.strip() and not l.startswith("#")]
    except Exception:
        return ""
    return ("軟件工程對話,廣東話夾英文專有名詞。常用詞:" + ", ".join(ws)) if ws else ""
CONTEXT = _ctx()
OPUS_PROTO = "diction.opus.v1"

_orig_create = srv.create_app
def create_app(config):
    from fastapi import WebSocket, WebSocketDisconnect
    app = _orig_create(config)
    st = app.state.server
    subs = set()
    async def relay(msg):
        for w in list(subs):
            try: await w.send_text(msg)
            except Exception: subs.discard(w)

    def _authed(ws):
        auth = ws.headers.get("authorization", "")
        key = auth[7:].strip() if auth.startswith("Bearer ") else ws.query_params.get("token", "")
        return not st.api_keys_set or key in st.api_keys_set

    from fastapi import Request, Response
    @app.get("/v1/kb/vocab")
    async def vocab_get(request: Request):
        k = request.headers.get("authorization", "")[7:].strip()
        if st.api_keys_set and k not in st.api_keys_set: return Response(status_code=403)
        return Response(kbvocab.read(), media_type="text/plain; charset=utf-8")
    @app.put("/v1/kb/vocab")
    async def vocab_put(request: Request):
        k = request.headers.get("authorization", "")[7:].strip()
        if st.api_keys_set and k not in st.api_keys_set: return Response(status_code=403)
        kbvocab.write((await request.body()).decode("utf-8")); return Response("ok")

    @app.websocket("/v1/kb/subscribe")
    async def kb_sub(ws: WebSocket):
        if not _authed(ws):
            await ws.close(code=4403); return
        await ws.accept(); subs.add(ws)
        try:
            while True:
                await ws.receive_text()   # keepalive ping
        except Exception:
            pass
        finally:
            subs.discard(ws)

    @app.websocket("/v1/audio/stream")
    async def ws_stream(ws: WebSocket):
        # auth: Bearer header (Diction sends it) or ?token=
        auth = ws.headers.get("authorization", "")
        key = auth[7:].strip() if auth.startswith("Bearer ") else ws.query_params.get("token", "")
        if st.api_keys_set and key not in st.api_keys_set:
            await ws.close(code=4403); return
        offered = [p.strip() for p in ws.headers.get("sec-websocket-protocol", "").split(",")]
        use_opus = ws.query_params.get("codec") == "opus" and OPUS_PROTO in offered
        await ws.accept(subprotocol=OPUS_PROTO if OPUS_PROTO in offered else None)
        lang_q = ws.query_params.get("language", "")
        lang = LANGS.get(lang_q.lower(), "Cantonese")  # 粵語為預設(en/auto 都當廣東話夾英文)
        if lang_q.lower() in ("en", "auto", ""): lang = "Cantonese"
        if lang_q.lower() == "detect": lang = None  # 自動偵測: 講英文出英文
        partial = ws.query_params.get("partial") == "1"
        loop = asyncio.get_running_loop()
        sess = st.session
        state = await loop.run_in_executor(st.executor, lambda: sess.init_streaming(language=lang, context=CONTEXT, chunk_size_sec=0.7 if partial else 1.0))
        last_sent = ("", "")
        ff = None
        if use_opus:
            ff = await asyncio.create_subprocess_exec("ffmpeg", "-loglevel", "error", "-i", "pipe:0",
                "-f", "s16le", "-ar", "16000", "-ac", "1", "pipe:1",
                stdin=asyncio.subprocess.PIPE, stdout=asyncio.subprocess.PIPE)
        q: asyncio.Queue = asyncio.Queue()
        t_open = time.time(); n_bytes = 0

        async def feed(pcm_bytes):
            nonlocal state
            pcm = np.frombuffer(pcm_bytes[: len(pcm_bytes) // 2 * 2], dtype=np.int16).astype(np.float32) / 32768.0
            if pcm.size:
                async with st.inference_lock:
                    state = await loop.run_in_executor(st.executor, sess.feed_audio, pcm, state)

        async def pump_ffmpeg():
            while True:
                b = await ff.stdout.read(3200)
                if not b: break
                await q.put(b)
            await q.put(None)

        async def worker():
            nonlocal last_sent
            while True:
                b = await q.get()
                if b is None: break
                await feed(b)
                if partial:
                    t = kbnum.convert(kbvocab.apply(kbfuzzy.normalize(cc.convert(state.text or ""), False)))
                    stab = cc.convert(state.stable_text or "")
                    if not t.startswith(stab): stab = ""  # 穩定部分必須係全文開頭
                    key = (t, stab)
                    if t and key != last_sent:
                        last_sent = key
                        msg = json.dumps({"type": "partial", "text": t, "stable": stab}, ensure_ascii=False)
                        await relay(msg)
                        try: await ws.send_text(msg)
                        except Exception: break

        wtask = asyncio.create_task(worker())
        ptask = asyncio.create_task(pump_ffmpeg()) if ff else None
        try:
            while True:
                m = await ws.receive()
                if m["type"] == "websocket.disconnect": return
                if m.get("bytes") is not None:
                    n_bytes += len(m["bytes"])
                    if ff: ff.stdin.write(m["bytes"]); await ff.stdin.drain()
                    else: await q.put(m["bytes"])
                elif m.get("text") is not None:
                    try: act = json.loads(m["text"]).get("action")
                    except Exception: act = None
                    if act == "done":
                        t_done = time.time(); break
            if ff:
                ff.stdin.close(); await ptask   # ffmpeg 吐晒剩低嘅 PCM
            else:
                await q.put(None)
            await wtask
            async with st.inference_lock:
                state = await loop.run_in_executor(st.executor, sess.finish_streaming, state)
            txt = cc.convert(state.text or "")
            raw_txt = txt
            txt = kbnum.convert(kbvocab.apply(kbfuzzy.normalize(txt, True)))
            if txt != raw_txt: print(f"[FUZZY] {raw_txt} => {txt}", flush=True)
            print(f"[STREAM] 錄音{t_done-t_open:.1f}s 收到{n_bytes}bytes 撳停後等{time.time()-t_done:.2f}s -> {txt}", flush=True)
            fmsg = json.dumps({"type": "final", "text": txt}, ensure_ascii=False)
            if partial: await relay(fmsg)
            await ws.send_text(fmsg)
            await ws.close()
        except WebSocketDisconnect:
            pass
        finally:
            wtask.cancel()
            if ff and ff.returncode is None: ff.kill()
    return app
srv.create_app = create_app

from mlx_qwen3_asr.cli import main
sys.argv = ["mlx-qwen3-asr", "serve"] + sys.argv[1:]
main()
