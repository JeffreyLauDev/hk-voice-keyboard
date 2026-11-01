import Foundation

enum KB {
    static let group = "group.com.example.hkvoicekeyboard"
    static var defaults: UserDefaults { UserDefaults(suiteName: group) ?? .standard }
    static let defaultURL = "https://your-mac-mini.your-tailnet.ts.net:8443"
    // keyboard -> app
    static let start = "jk.start", stop = "jk.stop"
    // app -> keyboard
    static let text = "jk.text", state = "jk.state"
    static func post(_ name: String) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(name as CFString), nil, nil, true)
    }
    /// App 仲喺背景待機(心跳 3 秒內)
    static var appAlive: Bool { Date().timeIntervalSince1970 - defaults.double(forKey: "hb") < 3 }
}

final class DarwinObserver {
    private let handler: () -> Void
    init(_ name: String, handler: @escaping () -> Void) {
        self.handler = handler
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), Unmanaged.passUnretained(self).toOpaque(), { _, obs, _, _, _ in
            guard let obs else { return }
            Unmanaged<DarwinObserver>.fromOpaque(obs).takeUnretainedValue().handler()
        }, name as CFString, nil, .deliverImmediately)
    }
    deinit { CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(), Unmanaged.passUnretained(self).toOpaque()) }
}
