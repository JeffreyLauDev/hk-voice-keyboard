import SwiftUI

@main struct JKApp: App {
    @StateObject private var rec = Recorder.shared
    var body: some Scene {
        WindowGroup {
            ContentView().environmentObject(rec)
                .onOpenURL { _ in rec.arm(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { rec.startDictation() } }
                .onAppear {
                    let a = CommandLine.arguments
                    if let i = a.firstIndex(of: "-selftest"), a.count > i + 2 { rec.runSelfTest(wav: a[i + 1], out: a[i + 2]) }
                }
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var rec: Recorder
    @State private var url = KB.defaults.string(forKey: "url") ?? KB.defaultURL
    @State private var token = KB.defaults.string(forKey: "token") ?? ""
    var body: some View {
        NavigationStack {
            Form {
                Section("伺服器(你部 Mac mini)") {
                    TextField("URL", text: $url).textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("API key", text: $token)
                    Button("儲存") { KB.defaults.set(url, forKey: "url"); KB.defaults.set(token, forKey: "token") }
                }
                Section("狀態") {
                    Text(rec.status)
                    if !rec.live.isEmpty { Text(rec.live).foregroundStyle(.secondary) }
                    Button(rec.armed ? "停止待機" : "開始待機") { rec.armed ? rec.disarm() : rec.arm() }
                }
                Section("用法") {
                    Text("1. 設定 → 一般 → 鍵盤 → 新增鍵盤 → HK Voice Keyboard,開「允許完整取用」\n2. 喺任何 app 長撳地球掣,揀 HK Voice Keyboard\n3. 撳咪:第一次會跳嚟呢度開始待機,跟住左上角返去原本個 app\n4. 之後撳咪即講,邊講邊出字,再撳停止")
                        .font(.footnote)
                }
            }.navigationTitle("HK Voice Keyboard")
        }
    }
}
