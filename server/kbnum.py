# 中文數字 -> 阿拉伯數字(保守):連續 2 個數字字、或單個數字後面跟量詞先轉;「刪N個字」指令唔郁。
import re
D = {"零": 0, "〇": 0, "一": 1, "二": 2, "兩": 2, "三": 3, "四": 4, "五": 5, "六": 6, "七": 7, "八": 8, "九": 9}
U = {"十": 10, "百": 100, "千": 1000}
RUN = re.compile("[零〇一二兩三四五六七八九十百千]+")
MEAS = "個點號樓蚊嚟日月年分度歲次件位張部碼粒隻條杯本份秒鐘萬億%"
GRAM = re.compile("([一二兩三四五六七八九]千)?(零?[一二兩三四五六七八九]百)?(零?[一二三四五六七八九]?十)?零?[一二兩三四五六七八九]?")
def _val(s):
    if not GRAM.fullmatch(s) or re.fullmatch("[一二兩三四五六七八九]十", s) is None and re.fullmatch("[一二兩三四五六七八九]{2,}十", s):
        return "".join("10" if c == "十" else str(D[c]) for c in s)
    if re.fullmatch("[零〇一二兩三四五六七八九]+", s):
        return "".join(str(D[c]) for c in s)
    total, cur = 0, 0
    for c in s:
        if c in D: cur = D[c]
        else:
            total += (cur or 1) * U[c]; cur = 0
    return str(total + cur)
def convert(t):
    def rep(m):
        s, tail = m.group(0), t[m.end():m.end() + 4]
        if re.match(r"\s*(個|隻|只|粒)?\s*(字|自)", tail): return s
        if len(s) == 1 and not (tail[:1] and tail[0] in MEAS): return s
        return _val(s)
    return RUN.sub(rep, t)
