# HK Voice Keyboard 🎙️⌨️

An iPhone keyboard that types **Hong Kong Traditional Chinese** from your voice — Cantonese mixed with English — powered by **Qwen3-ASR running on your own Mac mini**. Nothing goes to the cloud; audio travels only between your phone and your Mac over Tailscale.

粵語夾英文語音輸入 keyboard,用你自己部 Mac mini 行 Qwen3-ASR,輸出香港繁體,邊講邊出字。

## Features
- **Cantonese + English code-switching**, output in HK Traditional (OpenCC `s2hk`).
- **Streaming** — text appears while you speak, not after you stop.
- **Voice commands** after the wake word **「鍵盤」**: 刪除 / 刪除N個字 / 換行 / 句號 逗號 問號 感嘆號 / 全部清除 / 取消 / 完成.
- **Phonetic (Jyutping) fuzzy matching** — ASR often writes command words as homophones (刪除 → 產除/剷除/山除, 換行 → 換韓/下一項). Commands are matched by Cantonese *pronunciation*, deterministic, no LLM, ~0 ms. Everyday sentences like 「我要買個鍵盤,好貴」 are left alone.
- Native-style **emoji panel** (7×4 pages, categories, recents).
- Ignores accidental taps (too short / no speech).

## How it works
```
iPhone keyboard extension ──(Darwin notification + App Group)──► host app (background audio, records mic)
host app ──WebSocket PCM16 16 kHz──► Tailscale HTTPS ──► Mac mini: serve_tc.py (Qwen3-ASR 1.7B via mlx-qwen3-asr)
Mac mini ──partial/final text (OpenCC + Jyutping command normaliser)──► host app ──► keyboard types the diff
```
iOS keyboards can't use the microphone directly, so the small host app keeps recording alive in the background and the keyboard remote-controls it.

## Setup
### 1. Mac mini server (Apple Silicon)
```bash
brew install ffmpeg uv
uv venv --python 3.12 ~/qwen-asr/.venv && cd ~/qwen-asr
uv pip install --python .venv/bin/python -r /path/to/repo/server/requirements.txt
cp /path/to/repo/server/{serve_tc.py,kbfuzzy.py} .
export MLX_ASR_API_KEY=$(openssl rand -hex 16)      # keep this safe
.venv/bin/python serve_tc.py --host 127.0.0.1 --port 8765 --model Qwen/Qwen3-ASR-1.7B
```
Run it at boot with launchd: see `server/qwen-asr.plist.example`.
Expose it privately to your phone with Tailscale (enable HTTPS in your tailnet):
```bash
tailscale serve --bg --https=8443 http://127.0.0.1:8765
```
The server only listens on `127.0.0.1`; Tailscale is the only way in, and the API key is required.

### 2. iOS app
Requires Xcode, an Apple Developer account (free works for personal install), and [XcodeGen](https://github.com/yonaskolb/XcodeGen).
1. In `ios/project.yml` set your `DEVELOPMENT_TEAM`, and change `com.example` / the App Group (`group.com.example.hkvoicekeyboard`, also in `ios/Shared/Shared.swift`) to your own IDs.
2. Set `defaultURL` in `ios/Shared/Shared.swift` to your Tailscale URL (or type it in the app).
3. `cd ios && xcodegen generate && open HKVoiceKeyboard.xcodeproj`, enable the App Group capability on both targets, build to your phone.
4. On the iPhone: Settings → General → Keyboard → Add keyboard → HK Voice Keyboard → **Allow Full Access**. Open the app, paste URL + API key, tap **開始待機**. Keep Tailscale on.

## Customising voice commands
- Command words & homophone lists: `ios/Keyboard/VoiceCommands.swift` (the word lists at the top).
- Phonetic matcher: `server/kbfuzzy.py` (`CMDS`, `STOP` list for everyday words that sound like commands).
- Test: `pip install ToJyutping && python tests/test_kbfuzzy.py`
- To see what the model actually writes for your voice: `grep -E "\[STREAM\]|\[FUZZY\]" ~/qwen-asr/server.log`

## Caveats
- The "open the host app from the keyboard" trick uses non-public APIs → **development-signed builds only, not App Store compatible**.
- The server log records transcripts (`[STREAM]` lines). Delete those prints if you care about privacy.
- Built and tested on Mac mini M-series, macOS 27, Xcode 27. Your mileage may vary.
- Qwen3-ASR's accuracy on Cantonese varies; punctuation is inconsistent; very short audio can hallucinate (「係。」), which is why the app has a speech-detection gate.

## Credits
[Qwen3-ASR](https://github.com/QwenLM/Qwen3-ASR) · [mlx-qwen3-asr](https://pypi.org/project/mlx-qwen3-asr/) · [OpenCC](https://github.com/BYVoid/OpenCC) · [ToJyutping](https://github.com/CanCLID/ToJyutping) · [XcodeGen](https://github.com/yonaskolb/XcodeGen)

## License
MIT
