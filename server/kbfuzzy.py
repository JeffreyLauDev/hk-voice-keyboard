# 「鍵盤」指令讀音模糊比對(確定性,無 AI):
# 「鍵盤」後面嗰句 -> 粵拼 -> 同標準指令逐音節比(聲母同組、韻尾相近、忽略聲調)-> 改寫成標準字
import re
import ToJyutping as TJ

WAKE = re.compile("(鍵盤|鍵般|鍵磐|鍵盘|件盤|簡盤|健盤|劍盤|keyboard)", re.I)
PUNCT = "，,。.！!？?、：:；; \n\t"
_GRP = {"z": "c", "s": "c", "c": "c", "l": "n", "n": "n", "gw": "g", "kw": "k", "ng": "", "": ""}
_INI = re.compile(r"^(ng|gw|kw|[bpmfdtnlgkhwzcsj])?(.*?)([1-6])?$")

def _key(syl):
    m = _INI.match(syl)
    ini, fin = m.group(1) or "", m.group(2)
    fin = re.sub(r"ng$", "n", fin); fin = re.sub(r"[kt]$", "t", fin); fin = re.sub(r"p$", "t", fin)
    fin = fin.replace("oe", "eo")
    return (_GRP.get(ini, ini), fin)

_cache = {}
def syls(text):
    if text in _cache: return _cache[text]
    out = []
    for ch, jp in TJ.get_jyutping_list(text):
        if jp is None: return None
        out.append(_key(jp))
    _cache[text] = out
    return out

def _build(words):
    return [(w, syls(w)) for w in words]

# 標準詞 -> 改寫後嘅標準字(俾現有規則認)
CMDS = {
    "刪除": _build(["刪除", "剷除", "打錯", "刪走", "剷走", "撤銷", "撤回", "重寫", "重打", "刪除呢一項", "刪除呢一句", "刪除頭先嗰句", "唔要頭先嗰句", "唔要呢句", "唔要嗰句", "刪除上一句", "唔要啱啱嗰句", "剷咗佢", "刪咗佢", "刪除一句", "撤銷上一句"]),
    "換行": _build(["換行", "下一行", "換下一行", "新一行", "落一行", "轉行", "另起一行"]),
    "句號": _build(["句號"]), "逗號": _build(["逗號"]), "問號": _build(["問號"]), "感嘆號": _build(["感嘆號", "驚嘆號"]),
}
DELV = _build(["刪除", "剷除", "刪走", "剷走", "刪", "剷"])
NUM = "[0-9一二兩三四五六七八九十]+"
DELN = re.compile("^(.{1,2}?)(%s)\\s*(?:個|隻|只|粒)?\\s*(?:字|自|事|寺)$" % NUM)
_NUMV = {"一": 1, "二": 2, "兩": 2, "三": 3, "四": 4, "五": 5, "六": 6, "七": 7, "八": 8, "九": 9, "十": 10}

def _toint(s):
    if s.isdigit(): return int(s)
    if s.startswith("十") and len(s) == 2: return 10 + _NUMV.get(s[1], 0)
    return _NUMV.get(s[0], 1)

def _ed(a, b):
    d = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        p, d[0] = d[0], i
        for j, y in enumerate(b, 1):
            p, d[j] = d[j], min(d[j] + 1, d[j - 1] + 1, p + (x != y))
    return d[-1]

def _fin(f): return f.replace("aa", "a").replace("ou", "o").replace("ei", "e")

def _cost(a, b):
    """一個音節嘅差距:0 同音,0.5 近音,1 唔似"""
    if a == b: return 0
    ini_ok, fa, fb = a[0] == b[0], _fin(a[1]), _fin(b[1])
    if fa == fb: return 0.5                       # 韻母一樣,聲母唔同
    if ini_ok and _ed(fa, fb) <= 1: return 0.5    # 聲母一樣,韻母差一個音
    return 1

def _match(clause, table):
    c = syls(clause)
    if not c: return False
    for _, s in table:
        if not s or len(s) != len(c): continue
        costs = [_cost(x, y) for x, y in zip(c, s)]
        if 1 in costs: continue                   # 有一個音完全唔似就唔中
        if costs[0] > 0 and len(c) <= 2: continue # 短詞第一個音要同音
        if sum(costs) <= 0.5 * max(1, len(c) // 2): return True
    return False

# 日常詞語,讀音似指令但唔係指令
STOP = set("換人 換新 換錢 換衫 換電 山水 重視 重量 產量 打算 打針 打交 打工".split())

def classify(clause):
    """回傳改寫後嘅標準字,或 None"""
    if not clause or len(clause) > 10 or clause in STOP: return None
    m = DELN.match(clause)
    if m:
        if _match(m.group(1), DELV):
            n = _toint(m.group(2))
            if 1 <= n <= 50: return "刪除%d個字" % n
        return None
    for out, table in CMDS.items():
        if _match(clause, table): return out
    return None

def normalize(text, final):
    out, pos = [], 0
    for w in list(WAKE.finditer(text)):
        if w.start() < pos: continue
        rest = text[w.end():]; after = rest.lstrip(PUNCT); skipped = len(rest) - len(after)
        if not after: continue
        m = re.search("[" + re.escape(PUNCT) + "]", after)
        clause = after[: m.start()] if m else after
        if not m and not final: continue        # 句仲未完
        c = classify(clause)
        if not c or c == clause: continue
        s = w.end() + skipped
        out.append(text[pos:s]); out.append(c); pos = s + len(clause)
    out.append(text[pos:])
    return "".join(out)
