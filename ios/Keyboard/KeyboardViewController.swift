import UIKit
import SwiftUI

final class KeyboardViewController: UIInputViewController {
    private var textObs: DarwinObserver?, stateObs: DarwinObserver?
    private var inserted = ""
    private var recording = false
    private let mic = UIButton(type: .system)
    private let label = UILabel()
    private var lastSeq = 0
    private let emoji = EmojiPanel()
    private var heightC: NSLayoutConstraint!

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .secondarySystemBackground
        label.text = "撳咪開始"; label.font = .systemFont(ofSize: 14); label.textColor = .secondaryLabel; label.textAlignment = .center
        mic.setImage(UIImage(systemName: "mic.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 34)), for: .normal)
        mic.tintColor = .white; mic.backgroundColor = .systemBlue; mic.layer.cornerRadius = 36
        mic.addTarget(self, action: #selector(micTapped), for: .touchUpInside)
        func key(_ sym: String, _ sel: Selector) -> UIButton {
            let b = UIButton(type: .system)
            b.setImage(UIImage(systemName: sym, withConfiguration: UIImage.SymbolConfiguration(pointSize: 20)), for: .normal)
            b.backgroundColor = .systemBackground; b.layer.cornerRadius = 8; b.tintColor = .label
            b.addTarget(self, action: sel, for: .touchUpInside); return b
        }
        let emo = key("face.smiling", #selector(showEmoji))
        let del = key("delete.left", #selector(del)), space = key("space", #selector(spaceTap)), ret = key("return", #selector(retTap))
        let row = UIStackView(arrangedSubviews: [emo, space, mic, del, ret]); row.axis = .horizontal; row.spacing = 8; row.alignment = .center; row.distribution = .fill
        let col = UIStackView(arrangedSubviews: [label, row]); col.axis = .vertical; col.spacing = 8; col.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(col)
        for b in [emo, space, del, ret] { b.widthAnchor.constraint(equalToConstant: 44).isActive = true; b.heightAnchor.constraint(equalToConstant: 44).isActive = true }
        space.widthAnchor.constraint(greaterThanOrEqualToConstant: 30).isActive = true
        mic.widthAnchor.constraint(equalToConstant: 72).isActive = true; mic.heightAnchor.constraint(equalToConstant: 72).isActive = true
        NSLayoutConstraint.activate([col.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10), col.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10), col.centerYAnchor.constraint(equalTo: view.centerYAnchor), ])
        heightC = view.heightAnchor.constraint(equalToConstant: 150); heightC.isActive = true
        emoji.translatesAutoresizingMaskIntoConstraints = false; emoji.isHidden = true; emoji.backgroundColor = .secondarySystemBackground
        view.addSubview(emoji)
        NSLayoutConstraint.activate([emoji.topAnchor.constraint(equalTo: view.topAnchor), emoji.bottomAnchor.constraint(equalTo: view.bottomAnchor), emoji.leadingAnchor.constraint(equalTo: view.leadingAnchor), emoji.trailingAnchor.constraint(equalTo: view.trailingAnchor)])
        emoji.onInsert = { [weak self] e in self?.textDocumentProxy.insertText(e) }
        emoji.onDelete = { [weak self] in self?.textDocumentProxy.deleteBackward() }
        emoji.onABC = { [weak self] in self?.hideEmoji() }
        textObs = DarwinObserver(KB.text) { [weak self] in DispatchQueue.main.async { self?.onText() } }
        stateObs = DarwinObserver(KB.state) { [weak self] in DispatchQueue.main.async { self?.onText() } }
    }

    @objc func showEmoji() { emoji.refresh(); emoji.isHidden = false; heightC.constant = 268 }
    func hideEmoji() { emoji.isHidden = true; heightC.constant = 150 }
    private var linkHost: UIHostingController<AnyView>?
    private func showOpenLink(_ url: URL) {
        label.text = "撳下面藍色掣開 app,開咗之後撳左上角返嚟"
        linkHost?.view.removeFromSuperview(); linkHost?.removeFromParent()
        let v = Link(destination: url) {
            Text("開 HK Voice Keyboard").font(.system(size: 17, weight: .semibold)).foregroundColor(.white)
                .frame(maxWidth: .infinity, minHeight: 56).background(Color.blue).clipShape(RoundedRectangle(cornerRadius: 12))
        }
        let h = UIHostingController(rootView: AnyView(v)); h.view.backgroundColor = .clear
        addChild(h); h.view.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(h.view); h.didMove(toParent: self)
        NSLayoutConstraint.activate([h.view.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10), h.view.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10), h.view.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -10), h.view.heightAnchor.constraint(equalToConstant: 56)])
        linkHost = h
    }
    @objc func nextKB() { advanceToNextInputMode() }
    @objc func del() { textDocumentProxy.deleteBackward() }
    @objc func spaceTap() { textDocumentProxy.insertText(" ") }
    @objc func retTap() { textDocumentProxy.insertText("\n") }

    @objc func micTapped() {
        if recording { KB.post(KB.stop); label.text = "處理中…"; return }
        if KB.appAlive {
            linkHost?.view.removeFromSuperview(); linkHost?.removeFromParent(); linkHost = nil
            inserted = ""; recording = true; setRecordingUI(true); KB.post(KB.start)
        } else {
            label.text = "開緊 app… 開咗之後撳左上角返嚟"
            open(URL(string: "hkvoicekb://record")!)
        }
    }

    private func setRecordingUI(_ on: Bool) {
        mic.backgroundColor = on ? .systemRed : .systemBlue
        mic.setImage(UIImage(systemName: on ? "stop.fill" : "mic.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 34)), for: .normal)
        label.text = on ? "聆聽中…(再撳停止)" : "撳咪開始"
    }

    private func onText() {
        let d = KB.defaults; let seq = d.integer(forKey: "seq")
        guard seq != lastSeq else { return }; lastSeq = seq
        let type = d.string(forKey: "type") ?? "", text = d.string(forKey: "text") ?? ""
        switch type {
        case "state":
            if text == "recording" { if !recording { inserted = ""; recording = true; setRecordingUI(true) } }
        case "partial":
            if recording {
                let r = VoiceCommands.render(text, final: false); apply(r.text)
                if r.stop { KB.post(KB.stop); label.text = r.cancel ? "已取消" : "處理中…" }
            }
        case "final": apply(VoiceCommands.render(text, final: true).text); inserted = ""; recording = false; setRecordingUI(false)
        case "error": recording = false; setRecordingUI(false); label.text = "出錯:" + text
        default: break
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
