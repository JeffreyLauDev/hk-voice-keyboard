import SwiftUI

@main struct JKApp: App {
    @StateObject private var rec = Recorder.shared
    var body: some Scene {
        WindowGroup {
            ContentView().environmentObject(rec)
                .onOpenURL { url in
                    if url.host == "settings" { return }
                    rec.arm()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { rec.startDictation() }
                }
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
                Section {
                    Button { rec.armed ? rec.disarm() : rec.arm() } label: {
                        Text(rec.armed ? "停止待機" : "開始待機").font(.title3.bold()).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent).tint(rec.armed ? .red : .green).controlSize(.large)
                    Text(rec.status)
                    if !rec.live.isEmpty { Text(rec.live).foregroundStyle(.secondary) }
                }
                Section("伺服器(你部 Mac mini)") {
                    TextField("URL", text: $url).textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("API key", text: $token)
                    Button("儲存") { KB.defaults.set(url, forKey: "url"); KB.defaults.set(token, forKey: "token") }
                }
                Section("發送") {
                    Toggle("「鍵盤發送」一律撳 Enter", isOn: Binding(get: { KB.defaults.bool(forKey: "sendAlways") }, set: { KB.defaults.set($0, forKey: "sendAlways") }))
                    Text("關:只喺輸入欄 return 鍵係「發送/前往」時先撳 Enter。開:任何 app 都撳 Enter(可能變咗換行)。").font(.footnote).foregroundStyle(.secondary)
                }
                Section("我嘅詞表(伺服器即時生效)") {
                    NavigationLink("編輯詞表") { VocabView(url: url, token: token) }
                }
                Section("用法") {
                    Text("1. 設定 → 一般 → 鍵盤 → 新增鍵盤 → Jeffrey Keyboard,開「允許完整取用」\n2. 喺任何 app 長撳地球掣,揀 Jeffrey Keyboard\n3. 撳咪:第一次會跳嚟呢度開始待機,跟住左上角返去原本個 app\n4. 之後撳咪即講,邊講邊出字,再撳停止")
                        .font(.footnote)
                }
            }.navigationTitle("Jeffrey Keyboard")
        }
    }
}

struct VocabView: View {
    let url: String, token: String
    @State private var text = ""
    @State private var msg = "載入中…"
    private var endpoint: URL? { URL(string: url.trimmingCharacters(in: .whitespaces) + "/v1/kb/vocab") }
    private func req(_ method: String) -> URLRequest? {
        guard let u = endpoint else { return nil }
        var r = URLRequest(url: u); r.httpMethod = method
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization"); return r
    }
    private func load() {
        guard let r = req("GET") else { msg = "URL 唔啱"; return }
        URLSession.shared.dataTask(with: r) { d, resp, e in
            DispatchQueue.main.async {
                if let d, (resp as? HTTPURLResponse)?.statusCode == 200 { text = String(decoding: d, as: UTF8.self); msg = "每行一個詞;「錯字=>正字」會直接改寫" }
                else { msg = "載入失敗:\(e?.localizedDescription ?? "HTTP \((resp as? HTTPURLResponse)?.statusCode ?? 0)")" }
            }
        }.resume()
    }
    private func save() {
        guard var r = req("PUT") else { return }
        r.httpBody = Data(text.utf8); msg = "儲存中…"
        URLSession.shared.dataTask(with: r) { _, resp, e in
            DispatchQueue.main.async { msg = (resp as? HTTPURLResponse)?.statusCode == 200 ? "已儲存,即時生效" : "儲存失敗:\(e?.localizedDescription ?? "HTTP \((resp as? HTTPURLResponse)?.statusCode ?? 0)")" }
        }.resume()
    }
    var body: some View {
        VStack(alignment: .leading) {
            Text(msg).font(.footnote).foregroundStyle(.secondary).padding(.horizontal)
            TextEditor(text: $text).font(.system(.body, design: .monospaced)).textInputAutocapitalization(.never).autocorrectionDisabled().padding(.horizontal, 8)
        }
        .navigationTitle("詞表").toolbar { Button("儲存") { save() } }
        .onAppear(perform: load)
    }
}


