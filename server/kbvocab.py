import os, re
_P = os.path.join(os.path.dirname(os.path.abspath(__file__)), "vocab.txt")
_c = (0, [], [])
def _load():
    global _c
    m = os.path.getmtime(_P)
    if m == _c[0]: return
    rep, words = [], []
    for l in open(_P, encoding="utf-8"):
        l = l.strip()
        if not l or l.startswith("#"): continue
        if "=>" in l:
            a, b = l.split("=>", 1); rep.append((a.strip(), b.strip()))
        elif l.isascii():
            pat = r"(?<![A-Za-z0-9])" + r"\s*".join(re.escape(ch) for ch in l.replace(" ", "")) + r"(?![A-Za-z0-9])"
            words.append((re.compile(pat, re.I), l))
    rep.sort(key=lambda r: -len(r[0]))
    words.sort(key=lambda w: -len(w[1]))
    _c = (m, rep, words)
def apply(t):
    try: _load()
    except Exception: return t
    for a, b in _c[1]: t = t.replace(a, b)
    for rx, w in _c[2]: t = rx.sub(w, t)
    return t
def read():
    return open(_P, encoding="utf-8").read()
def write(s):
    tmp = _P + ".tmp"
    open(tmp, "w", encoding="utf-8").write(s); os.replace(tmp, _P)
