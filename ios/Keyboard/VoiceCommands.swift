import Foundation

/// 「鍵盤」+ 指令詞。由完整轉寫文字重新計出「應該顯示咩」,KeyboardViewController 再同畫面 diff。
enum VoiceCommands {
    struct Result { var text: String; var stop = false; var cancel = false; var send = false }

    private static let wakeRe = try! NSRegularExpression(pattern: "(鍵盤|鍵般|鍵磐|鍵盘|件盤|簡盤|健盤|劍盤|keyboard)", options: [.caseInsensitive])
    private static let punct = CharacterSet(charactersIn: "，,。.！!？?、：:；; \n\t")
    private static let sentenceEnd = CharacterSet(charactersIn: "，,。.！!？?、\n")
    private static let wakeFirst: Set<Character> = ["鍵", "件", "簡", "健", "劍"]
    private static let nums: [Character: Int] = ["一": 1, "二": 2, "兩": 2, "三": 3, "四": 4, "五": 5, "六": 6, "七": 7, "八": 8, "九": 9, "十": 10]

    private enum Cmd { case delN(Int), del, clear, cancel, done, send, newline, mark(String) }

    // ===== 詞表:日後見到新近音字,加落呢度就得 =====
    /// 「刪」嘅動詞(連近音字)
    private static let delVerbs = ["刪除", "删除", "剷除", "鏟除", "產除", "山除", "珊除", "閂除", "散除", "傘除", "攤除",
        "刪走", "剷走", "鏟走", "產走", "山走", "刪咗", "剷咗", "鏟咗", "產咗", "刪掉", "剷掉", "刪去", "剷去", "鏟去",
        "抹走", "擦走", "攞走", "拎走", "除走", "退格", "倒退", "刪", "剷", "鏟"]
    /// 只用喺「刪N個字」(後面有數字+字,唔易誤觸)嘅額外單字近音
    private static let delNExtra = ["清除", "產", "山", "珊", "散", "傘"]
    /// 「刪上一句」專用詞(單獨講就等於刪上一句)
    private static let undoWords = ["打錯咗", "打錯", "打错", "打措", "打撮", "講錯咗", "講錯", "讲错", "撤銷", "撤回", "撤消", "徹銷", "徹回",
        "重寫", "重新寫", "重打", "重新打", "重新講", "重講", "唔要頭先嗰句", "唔要嗰句", "唔要呢句", "唔要上一句", "唔要啱啱嗰句",
        "返轉頭", "返回上一步", "上一步", "復原", "還原"]
    /// 刪句時可以跟住嘅受詞
    private static let delObjects = ["呢一項", "呢一句", "呢句", "嗰一句", "嗰句", "上一句", "上句", "頭先嗰句", "頭先講嘅", "頭先", "啱啱嗰句", "啱啱講嘅", "啱啱", "呢個", "嗰個", "佢", "一句", "句"]
    /// 換行
    private static let newlineWords = ["下一行", "下一航", "下一杭", "下一項", "下一巷", "下一韓", "下一行", "下行", "落一行", "落行", "新一行", "新一航", "新行", "另起一行", "開新行",
        "換行", "换行", "換韓", "換航", "換杭", "換項", "換巷", "換恆", "還行", "環行", "幻行", "患行", "喚行", "轉行", "分行"]
    private static let newlinePrefix = ["換", "轉", "去", "落", "到", "再", "開"]
    private static let clearWords = ["全部清除", "清除全部", "全部清走", "清走全部", "全部刪除", "全部删除", "全部刪晒", "全部剷除", "全部鏟除", "全部產除", "全部刪走", "全部剷走",
        "清除晒", "清空晒", "刪晒", "剷晒", "鏟晒", "產晒", "清晒", "清空", "全部唔要", "成段唔要"]
    private static let cancelWords = ["取消", "取銷", "娶消"]
    private static let doneWords = ["完成", "完晒", "停止", "收工", "搞掂", "得啦"]
    /// 發送(打完字再撳 Enter)。英文字後面唔可以再接字母(避免 sending / sender)
    private static let sendWords = ["發送", "发送", "發出", "發咗佢", "發出去", "送出", "送出去", "傳送", "傳出", "傳出去", "寄出", "法送", "發從", "發鬆", "發頌", "發宋", "回車", "回车", "確認發送"]
    private static let sendEnglish = "(?:enter|send)"
    private static let sendTail = "(?:\\s*(?:得|啦|喇|咗佢|佢|出去|出|得喇|得啦|吧))?"
    private static let numWord = "[0-9一二兩三四五六七八九十]+"
    private static let charUnit = "(?:個|隻|只|粒|嘅)?\\s*(?:字|自|事|寺|次|格)"

    private static func alt(_ a: [String]) -> String {
        "(?:" + a.sorted { $0.count > $1.count }.map { NSRegularExpression.escapedPattern(for: $0) }.joined(separator: "|") + ")"
    }
    private static func toInt(_ s: String) -> Int {
        if let n = Int(s) { return n }
        if s == "十" { return 10 }
        if s.hasPrefix("十"), let d = s.last.flatMap({ nums[$0] }) { return 10 + d }   // 十一…
        return s.compactMap { nums[$0] }.first ?? 1
    }

    private static let rules: [(NSRegularExpression, (NSTextCheckingResult, String) -> Cmd)] = {
        func r(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: "^" + p, options: [.caseInsensitive]) }
        let filler = "(?:\\s*(?:返|番|埋|多|咗|再|最後|最尾|後面|尾)?\\s*)"
        return [
            // 刪 N 個字:刪除三個字 / 產五個字 / 刪返兩隻字 / 刪除最後三個字
            (r(alt(delVerbs + delNExtra) + filler + "(" + numWord + ")\\s*" + charUnit), { m, s in .delN(toInt((s as NSString).substring(with: m.range(at: 1)))) }),
            // 退 N 格(冇動詞):三個字 唔要 → 唔支援,避免誤觸
            (r(alt(clearWords)), { _, _ in .clear }),
            (r("(?:" + alt(sendWords) + "|" + sendEnglish + ")" + sendTail + "(?=$|[\\s，,。.！!？?、])"), { _, _ in .send }),
            (r(alt(cancelWords)), { _, _ in .cancel }),
            (r(alt(doneWords)), { _, _ in .done }),
            (r(alt(undoWords) + "(?:\\s*" + alt(delObjects) + ")?"), { _, _ in .del }),
            (r(alt(delVerbs) + "(?:\\s*" + alt(delObjects) + ")?"), { _, _ in .del }),
            (r("(?:" + alt(newlinePrefix) + "\\s*)?" + alt(newlineWords)), { _, _ in .newline }),
            (r("(?:句號|句号)"), { _, _ in .mark("。") }), (r("(?:逗號|逗号|豆號)"), { _, _ in .mark("，") }),
            (r("(?:問號|问号|文號)"), { _, _ in .mark("？") }), (r("(?:感嘆號|驚嘆號)"), { _, _ in .mark("！") }),
        ]
    }()

    private static func trimTail(_ s: String, _ set: CharacterSet) -> String {
        var s = s
        while let l = s.unicodeScalars.last, set.contains(l) { s.unicodeScalars.removeLast() }
        return s
    }
    private static func stripLead(_ s: String) -> String {
        var u = Substring(s)
        while let f = u.unicodeScalars.first, punct.contains(f) { u = u.dropFirst() }
        return String(u)
    }

    static func render(_ input: String, final: Bool) -> Result {
        var s = input, out = "", res = Result(text: "")
        while true {
            let ns = s as NSString
            guard let w = wakeRe.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else {
                if !final, let last = s.last, wakeFirst.contains(last) { s.removeLast() }   // 防「鍵」字閃現
                out += s; break
            }
            out += ns.substring(to: w.range.location)
            let wakeText = ns.substring(with: w.range)
            let afterRaw = ns.substring(from: w.range.location + w.range.length)
            let after = stripLead(afterRaw), an = after as NSString
            var hit: (Cmd, Int)?
            for (re, mk) in rules {
                if let m = re.firstMatch(in: after, range: NSRange(location: 0, length: an.length)) { hit = (mk(m, after), m.range.length); break }
            }
            guard let (cmd, len) = hit else {
                if !final && after.count <= 4 { break }          // 可能未講完,先唔打
                out += wakeText; s = afterRaw; continue          // 唔係指令,照打
            }
            switch cmd {
            case .delN(let n):
                out = trimTail(out, punct); out = String(out.dropLast(min(n, out.count)))
            case .del:
                out = trimTail(out, punct)
                if let r = out.unicodeScalars.indices.last(where: { sentenceEnd.contains(out.unicodeScalars[$0]) }) {
                    out = String(out.unicodeScalars[...r])
                } else { out = "" }
            case .clear: out = ""
            case .cancel: out = ""; res.cancel = true; res.stop = true
            case .done: out = trimTail(out, CharacterSet(charactersIn: "，, 、")); res.stop = true
            case .send: out = trimTail(out, CharacterSet(charactersIn: "，, 、")); res.stop = true; res.send = true
            case .newline: out = trimTail(out, CharacterSet(charactersIn: "，,、 ")) + "\n"
            case .mark(let p): out = trimTail(out, punct) + p
            }
            s = stripLead(an.substring(from: len))
        }
        res.text = out
        return res
    }
}
