"""讀音模糊比對測試:  python tests/test_kbfuzzy.py   (需要 pip install ToJyutping)"""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "server"))
import kbfuzzy as k

MUST_HIT = {
    "鍵盤產五個字": "鍵盤刪除5個字", "鍵盤產除五個字": "鍵盤刪除5個字", "鍵盤山除三隻字": "鍵盤刪除3個字",
    "鍵盤傘除兩個字": "鍵盤刪除2個字", "鍵盤換韓": "鍵盤換行", "鍵盤，換杭": "鍵盤，換行",
    "鍵盤下一項": "鍵盤換行", "鍵盤下一巷": "鍵盤換行", "鍵盤打措": "鍵盤刪除", "鍵盤剷咗佢": "鍵盤刪除",
    "鍵盤珊走": "鍵盤刪除", "鍵盤豆號": "鍵盤逗號", "鍵盤文號": "鍵盤問號", "鍵盤唔要啱啱嗰句": "鍵盤刪除",
}
MUST_PASS_THROUGH = ("我要買個鍵盤，好貴 鍵盤行街 我要買個鍵盤產品 鍵盤停電 鍵盤唔啱用 鍵盤好貴 我鍵盤打字好快 "
    "鍵盤山頂 鍵盤新年 鍵盤打算 鍵盤打工 鍵盤換錢 鍵盤換人 鍵盤換新 鍵盤下一次 鍵盤下一站 鍵盤山水 鍵盤重視 "
    "鍵盤重量 鍵盤唔要錢 鍵盤問題 鍵盤句子 鍵盤數字 鍵盤散步 鍵盤生日 鍵盤換衫 鍵盤完全 鍵盤銀行 鍵盤行山").split()

fail = 0
for src, want in MUST_HIT.items():
    got = k.normalize(src, True)
    if got != want: fail += 1; print("MISS  %s => %s (want %s)" % (src, got, want))
for src in MUST_PASS_THROUGH:
    got = k.normalize(src, True)
    if got != src: fail += 1; print("FALSE-POSITIVE  %s => %s" % (src, got))
print("%d hit-cases, %d pass-through cases, %d failures" % (len(MUST_HIT), len(MUST_PASS_THROUGH), fail))
sys.exit(1 if fail else 0)
