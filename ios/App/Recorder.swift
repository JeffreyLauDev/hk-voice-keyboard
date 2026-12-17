import AVFoundation
import Foundation

/// 背景待機 + 錄音 + WebSocket 串流去 Mac mini。keyboard 用 Darwin 通知遙控。
final class Recorder: ObservableObject {
    static let shared = Recorder()
    @Published var status = "未待機"
    @Published var live = ""
    @Published var armed = false

    private let engine = AVAudioEngine()
    private var task: URLSessionWebSocketTask?
    private var converter: AVAudioConverter?
    private let outFmt = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true)!
    private let lock = NSLock()
    private var _recording = false
    private var recording: Bool { get { lock.lock(); defer { lock.unlock() }; return _recording } set { lock.lock(); _recording = newValue; lock.unlock() } }
    private var hb: Timer?
    private var startObs: DarwinObserver?, stopObs: DarwinObserver?
    private var seq = 0
    private var sid = ""
    private var voicedFrames = 0   // 有聲嘅 sample 數(16kHz),tap 線程寫
    private let minVoicedSec = 0.35
    private var voiced: Bool { lock.lock(); defer { lock.unlock() }; return Double(voicedFrames) / 16000 >= minVoicedSec }

    func arm() {
        guard !armed else { return }
        AVAudioApplication.requestRecordPermission { ok in
            DispatchQueue.main.async {
                guard ok else { self.status = "冇咪權限:去 設定 → Jeffrey Keyboard 開咪"; return }
                self.startEngine()
            }
        }
    }

    private func startEngine() {
        do {
            let s = AVAudioSession.sharedInstance()
            try s.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetooth])
            try s.setActive(true)
            let input = engine.inputNode
            let inFmt = input.outputFormat(forBus: 0)
            converter = AVAudioConverter(from: inFmt, to: outFmt)
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: inFmt) { [weak self] buf, _ in self?.tap(buf, inFmt) }
            try engine.start()
        } catch { status = "開咪失敗:\(error.localizedDescription)"; return }
        armed = true; status = "待機中 — 可以返去其他 app 撳 keyboard 嘅咪"
        startObs = DarwinObserver(KB.start) { [weak self] in DispatchQueue.main.async { self?.startDictation() } }
        stopObs = DarwinObserver(KB.stop) { [weak self] in DispatchQueue.main.async { self?.stopDictation() } }
        hb?.invalidate()
        hb = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in KB.defaults.set(Date().timeIntervalSince1970, forKey: "hb") }
        RunLoop.main.add(hb!, forMode: .common)
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            guard let self else { return }
            try? AVAudioSession.sharedInstance().setActive(true)
            if !self.engine.isRunning { try? self.engine.start() }
        }
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            guard let self, (n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.ended.rawValue else { return }
            try? AVAudioSession.sharedInstance().setActive(true); try? self.engine.start()
        }
    }

    func disarm() {
        stopDictation(); engine.stop(); engine.inputNode.removeTap(onBus: 0)
        hb?.invalidate(); KB.defaults.set(0, forKey: "hb"); startObs = nil; stopObs = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        armed = false; status = "未待機"
    }

    // MARK: 錄音 → 串流
    private func tap(_ buf: AVAudioPCMBuffer, _ inFmt: AVAudioFormat) {
        guard recording, let conv = converter else { return }
        let cap = AVAudioFrameCount(Double(buf.frameLength) * 16000 / inFmt.sampleRate) + 32
        guard let out = AVAudioPCMBuffer(pcmFormat: outFmt, frameCapacity: cap) else { return }
        var given = false
        var err: NSError?
        conv.convert(to: out, error: &err) { _, st in
            if given { st.pointee = .noDataNow; return nil }
            given = true; st.pointee = .haveData; return buf
        }
        guard err == nil, out.frameLength > 0, let p = out.int16ChannelData?[0] else { return }
        // 音量偵測:每 160 sample(10ms)RMS > ~-42dB 當有聲
        let n = Int(out.frameLength); var v = 0, i = 0
        while i + 160 <= n {
            var sum: Float = 0
            for k in i..<(i + 160) { let x = Float(p[k]) / 32768; sum += x * x }
            if (sum / 160).squareRoot() > 0.008 { v += 160 }
            i += 160
        }
        if v > 0 { lock.lock(); voicedFrames += v; lock.unlock() }
        send(Data(bytes: p, count: n * 2))
    }

    func send(_ d: Data) { task?.send(.data(d)) { _ in } }

    func startDictation() {
        guard armed || selftest, !recording else { return }
        if !selftest && !engine.isRunning {
            let s = AVAudioSession.sharedInstance()
            try? s.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetooth])
            try? s.setActive(true)
            let inFmt = engine.inputNode.outputFormat(forBus: 0)
            converter = AVAudioConverter(from: inFmt, to: outFmt)
            engine.inputNode.removeTap(onBus: 0)
            engine.inputNode.installTap(onBus: 0, bufferSize: 1024, format: inFmt) { [weak self] buf, _ in self?.tap(buf, inFmt) }
            engine.prepare()
            do { try engine.start() } catch { sid = UUID().uuidString; publish(type: "error", text: "咪開唔到:\(error.localizedDescription)。開 Jeffrey Keyboard app 一次"); return }
        }
        let base = KB.defaults.string(forKey: "url") ?? KB.defaultURL
        let token = KB.defaults.string(forKey: "token") ?? ""
        guard var c = URLComponents(string: base.replacingOccurrences(of: "https://", with: "wss://").replacingOccurrences(of: "http://", with: "ws://")) else { return }
        c.path = "/v1/audio/stream"
        c.queryItems = [.init(name: "language", value: "yue"), .init(name: "partial", value: "1")]
        var req = URLRequest(url: c.url!)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let t = URLSession.shared.webSocketTask(with: req)
        task = t; t.resume()
        sid = UUID().uuidString
        live = ""
        lock.lock(); voicedFrames = 0; lock.unlock()
        recording = true; status = "聆聽中…"; publish(type: "state", text: "recording")
        receive(t)
    }

    func stopDictation() {
        guard recording, let t = task else { return }
        recording = false
        if !voiced {   // 撳錯/冇出聲:唔等結果,直接取消並清走已打嘅字
            task = nil; t.cancel(with: .normalClosure, reason: nil)
            live = ""; status = armed ? "待機中(太短/冇聲,已忽略)" : "完成"
            publish(type: "error", text: "冇收到聲音(咪冇聲或太短)。如果一直咁,開 Jeffrey Keyboard app 一次")
            return
        }
        status = "處理中…"
        t.send(.string("{\"action\":\"done\"}")) { _ in }
        publish(type: "state", text: "finishing")
    }

    private func receive(_ t: URLSessionWebSocketTask) {
        t.receive { [weak self] r in
            guard let self else { return }
            switch r {
            case .failure(let e):
                DispatchQueue.main.async { if self.task === t { self.status = "連線失敗:\(e.localizedDescription)"; self.recording = false; self.publish(type: "error", text: e.localizedDescription) } }
            case .success(let m):
                if case .string(let s) = m, let j = try? JSONSerialization.jsonObject(with: Data(s.utf8)) as? [String: Any], let txt = j["text"] as? String {
                    let type = (j["type"] as? String) ?? "final"
                    DispatchQueue.main.async {
                        if type == "final" && !self.voiced { self.live = ""; self.publish(type: "final", text: "") }
                        else if type == "partial" && !self.voiced { /* 未有人聲,忽略幻覺 */ }
                        else {
                        self.live = txt
                        self.publish(type: type, text: txt)
                        }
                        if type == "final" { self.status = self.armed ? "待機中" : "完成"; t.cancel(with: .normalClosure, reason: nil); if self.task === t { self.task = nil } }
                    }
                    if type == "final" { return }
                }
                self.receive(t)
            }
        }
    }

    private func publish(type: String, text: String) {
        seq += 1
        KB.defaults.set(["type": type, "text": text, "seq": seq, "sid": sid, "ts": Date().timeIntervalSince1970] as [String: Any], forKey: "msg")
        KB.post(type == "state" ? KB.state : KB.text)
    }

    // MARK: 自測(simulator):-selftest <wav 路徑> ,以真人講嘢速度餵 PCM
    var selftest = false
    func runSelfTest(wav: String, out: String) {
        selftest = true; recording = false
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: wav)) else { try? "no wav".write(toFile: out, atomically: true, encoding: .utf8); return }
        let pcm = data.dropFirst(44)
        startDictation()
        DispatchQueue.global().async {
            var log = ""; var i = pcm.startIndex
            while i < pcm.endIndex { let e = min(i + 640, pcm.endIndex); self.send(Data(pcm[i..<e])); i = e; Thread.sleep(forTimeInterval: 0.02) }
            self.stopDictation()
            Thread.sleep(forTimeInterval: 3)
            log = "seq=\(self.seq) live=\(self.live)"
            try? log.write(toFile: out, atomically: true, encoding: .utf8)
        }
    }
}
