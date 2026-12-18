import UIKit
import SwiftUI

final class KeyboardViewController: UIInputViewController {
    private var textObs: DarwinObserver?, stateObs: DarwinObserver?
    private var inserted = ""
    private var recording = false
    private let mic = UIButton(type: .system)
    private let label = UILabel()
    private var lastKey = ""
    private var mySid = ""
    private let emoji = EmojiPanel()
    private var heightC: NSLayoutConstraint!

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .secondarySystemBackground
        label.text = "撳咪開始"; label.font = .systemFont(ofSize: 11); label.textColor = .secondaryLabel; label.textAlignment = .center
        mic.setImage(UIImage(systemName: "mic.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 22)), for: .normal)
        mic.tintColor = .white; mic.backgroundColor = .systemBlue; mic.layer.cornerRadius = 14
        mic.addTarget(self, action: #selector(micTapped), for: .touchUpInside)
        let lp = UILongPressGestureRecognizer(target: self, action: #selector(micLong(_:))); lp.minimumPressDuration = 0.6
        mic.addGestureRecognizer(lp)
        func key(_ sym: String, _ sel: Selector) -> UIButton {
            let b = UIButton(type: .system)
            b.setImage(UIImage(systemName: sym, withConfiguration: UIImage.SymbolConfiguration(pointSize: 20)), for: .normal)
            b.backgroundColor = .systemBackground; b.layer.cornerRadius = 8; b.tintColor = .label
            b.addTarget(self, action: sel, for: .touchUpInside); return b
        }
        func holdDelete(_ b: UIButton) {
            b.removeTarget(nil, action: nil, for: .touchUpInside)
            b.addTarget(self, action: #selector(delDown), for: .touchDown)
            b.addTarget(self, action: #selector(delUp), for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])
        }
        let emo = key("face.smiling", #selector(showEmoji))
        let del = key("delete.left", #selector(delDown)), space = key("space", #selector(spaceTap)), ret = key("return", #selector(retTap))
        holdDelete(del)
        let row = UIStackView(arrangedSubviews: [emo, space, mic, del, ret]); row.axis = .horizontal; row.spacing = 8; row.alignment = .center; row.distribution = .fill
        let col = UIStackView(arrangedSubviews: [label, row]); col.axis = .vertical; col.spacing = 2; col.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(col)
        for b in [emo, space, del, ret] { b.widthAnchor.constraint(equalToConstant: 44).isActive = true; b.heightAnchor.constraint(equalToConstant: 40).isActive = true }
        space.widthAnchor.constraint(greaterThanOrEqualToConstant: 30).isActive = true
        mic.widthAnchor.constraint(equalToConstant: 64).isActive = true; mic.heightAnchor.constraint(equalToConstant: 48).isActive = true
        NSLayoutConstraint.activate([col.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10), col.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10), col.centerYAnchor.constraint(equalTo: view.centerYAnchor), ])
        heightC = view.heightAnchor.constraint(equalToConstant: 70); heightC.isActive = true
        emoji.translatesAutoresizingMaskIntoConstraints = false; emoji.isHidden = true; emoji.backgroundColor = .secondarySystemBackground
        view.addSubview(emoji)
        NSLayoutConstraint.activate([emoji.topAnchor.constraint(equalTo: view.topAnchor), emoji.bottomAnchor.constraint(equalTo: view.bottomAnchor), emoji.leadingAnchor.constraint(equalTo: view.leadingAnchor), emoji.trailingAnchor.constraint(equalTo: view.trailingAnchor)])
        emoji.onInsert = { [weak self] e in self?.textDocumentProxy.insertText(e) }
        emoji.onDelete = { [weak self] in self?.textDocumentProxy.deleteBackward() }
        emoji.onABC = { [weak self] in self?.hideEmoji() }
        textObs = DarwinObserver(KB.text) { [weak self] in DispatchQueue.main.async { self?.onText() } }
        stateObs = DarwinObserver(KB.state) { [weak self] in DispatchQueue.main.async { self?.onText() } }
    }

    private var delTimer: Timer?
    @objc func delDown() {
        textDocumentProxy.deleteBackward()
        delTimer?.invalidate()
        delTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self] _ in
            self?.delTimer = Timer.scheduledTimer(withTimeInterval: 0.07, repeats: true) { _ in self?.textDocumentProxy.deleteBackward() }
        }
    }
    @objc func delUp() { delTimer?.invalidate(); delTimer = nil }

    /// 轉 app / 收鍵盤:一律停錄音、清晒狀態,舊結果唔再打出嚟;之後撳咪就係全新一次
    private func resetSession() {
        if recording || !mySid.isEmpty { KB.post(KB.stop) }
        mySid = ""; inserted = ""; recording = false
        setRecordingUI(false)
        if let m = KB.defaults.dictionary(forKey: "msg"), let seq = m["seq"] as? Int {
            lastKey = "\(m["sid"] as? String ?? "")#\(seq)"
        }
    }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated); resetSession()
    }
    override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); resetSession() }

    @objc func showEmoji() { emoji.refresh(); emoji.isHidden = false; heightC.constant = 268 }
    func hideEmoji() { emoji.isHidden = true; heightC.constant = 70 }
    private var linkHost: UIHostingController<AnyView>?
    private func showOpenLink(_ url: URL) {
        label.text = "撳下面藍色掣開 app,開咗之後撳左上角返嚟"
        linkHost?.view.removeFromSuperview(); linkHost?.removeFromParent()
        let v = Link(destination: url) {
            Text("開 Jeffrey Keyboard").font(.system(size: 17, weight: .semibold)).foregroundColor(.white)
                .frame(maxWidth: .infinity, minHeight: 56).background(Color.blue).clipShape(RoundedRectangle(cornerRadius: 12))
        }
        let h = UIHostingController(rootView: AnyView(v)); h.view.backgroundColor = .clear
        addChild(h); h.view.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(h.view); h.didMove(toParent: self)
        NSLayoutConstraint.activate([h.view.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10), h.view.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10), h.view.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -10), h.view.heightAnchor.constraint(equalToConstant: 56)])
        linkHost = h
    }
    @objc func nextKB() { advanceToNextInputMode() }
    @objc func spaceTap() { textDocumentProxy.insertText(" ") }
    @objc func retTap() { textDocumentProxy.insertText("\n") }

    @objc func micLong(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        open(URL(string: "jeffreykb://settings")!)
    }
    @objc func micTapped() {
        if recording { KB.post(KB.stop); label.text = "處理中…"; return }
        if KB.appAlive {
            linkHost?.view.removeFromSuperview(); linkHost?.removeFromParent(); linkHost = nil
            inserted = ""; mySid = ""; recording = true; setRecordingUI(true); KB.post(KB.start)
        } else {
            label.text = "開緊 app… 開咗之後撳左上角返嚟"
            open(URL(string: "jeffreykb://record")!)
        }
    }

    private func setRecordingUI(_ on: Bool) {
        mic.backgroundColor = on ? .systemRed : .systemBlue
        mic.setImage(UIImage(systemName: on ? "stop.fill" : "mic.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 22)), for: .normal)
        label.text = on ? "聆聽中…(再撳停止)" : "撳咪開始"
    }

    private func onText() {
        guard let m = KB.defaults.dictionary(forKey: "msg"), let seq = m["seq"] as? Int else { return }
        let type = m["type"] as? String ?? "", text = m["text"] as? String ?? "", sid = m["sid"] as? String ?? ""
        let key = "\(sid)#\(seq)"; guard key != lastKey else { return }; lastKey = key
        if type == "state" && text == "recording" && mySid.isEmpty { mySid = sid }
        guard sid == mySid else { return }
        switch type {
        case "state":
            if text == "recording" { if !recording { inserted = ""; recording = true; setRecordingUI(true) } }
        case "partial":
            if recording {
                let r = VoiceCommands.render(text, final: false); apply(r.text)
                if r.stop { KB.post(KB.stop); label.text = r.cancel ? "已取消" : (r.send ? "發送中…" : "處理中…") }
            }
        case "final":
            KB.defaults.set(sid, forKey: "consumed")
            let r = VoiceCommands.render(text, final: true); apply(r.text); inserted = ""; recording = false; mySid = ""; setRecordingUI(false)
            if r.send { sendOut() }
        case "error": recording = false; mySid = ""; setRecordingUI(false); label.text = "出錯:" + text
        default: break
        }
    }

    /// 「鍵盤發送 / enter / send」:輸入欄 return 鍵係「發送/前往」類就撳 Enter;否則(例如 WhatsApp 嘅 return = 換行)只提示,唔亂插換行。
    /// 設定「發送一律撳 Enter」可強制撳。
    private func sendOut() {
        let t = textDocumentProxy.returnKeyType ?? .default
        let name: String = ["default", "go", "google", "join", "next", "route", "search", "send", "yahoo", "done", "emergency", "continue"][max(0, min(11, t.rawValue))]
        if t == .send || t == .go || t == .search || KB.defaults.bool(forKey: "sendAlways") {
            textDocumentProxy.insertText("\n"); label.text = "已發送(return=\(name))"
        } else {
            label.text = "呢個輸入欄 return=\(name),唔係發送鍵,請手動撳發送"
        }
    }

    /// 同已打入嘅字做 diff:只退格改變嘅尾巴,再補新字
    private func apply(_ t: String) {
        let a = Array(inserted), b = Array(t)
        var i = 0
        while i < a.count && i < b.count && a[i] == b[i] { i += 1 }
        for _ in 0..<(a.count - i) { textDocumentProxy.deleteBackward() }
        if i < b.count { textDocumentProxy.insertText(String(b[i...])) }
        inserted = t
    }

    /// keyboard extension 開 app:沿 responder chain 搵 UIApplication 嘅 open(_:options:completionHandler:)
    private func open(_ url: URL) {
        let openSel = sel_registerName("open:options:completionHandler:")
        typealias Fn = @convention(c) (AnyObject, Selector, NSURL, NSDictionary, AnyObject?) -> Void
        func call(_ n: AnyObject) -> Bool {
            guard n.responds(to: openSel), let imp = n.method(for: openSel) else { return false }
            unsafeBitCast(imp, to: Fn.self)(n, openSel, url as NSURL, NSDictionary(), nil)
            return true
        }
        // 1) 直接攞 UIApplication.sharedApplication(extension 編譯期用唔到,但 runtime 攞得到)
        if let cls = NSClassFromString("UIApplication") as? NSObject.Type,
           let app = cls.perform(NSSelectorFromString("sharedApplication"))?.takeUnretainedValue(), call(app) { return }
        // 2) 沿 responder chain 搵任何識得 open 嘅物件
        var r: UIResponder? = self
        while let n = r { if call(n) { return }; r = n.next }
        // 3) windowScene
        if let sc = view.window?.windowScene, call(sc) { return }
        // 4) 後備:extensionContext,失敗就顯示真人可撳嘅 Link 掣
        extensionContext?.open(url) { [weak self] ok in
            if !ok { DispatchQueue.main.async { self?.showOpenLink(url) } }
        }
    }
}
