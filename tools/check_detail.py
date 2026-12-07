"""문장 분석 검사: python3 check_detail.py <groupN.txt> <groupN.json>
- 모든 id 포함, similar 2개
- parts를 이어 붙이면 원래 문장(후리가나·문장부호·공백 제외)과 같아야 함
- 후리가나 형식, 읽기는 히라가나, 필수 필드, 품사 목록
"""
import json, re, sys

RX = re.compile(r"\[([^|\]]+)\|([^\]]+)\]")
POS = {"명사", "대명사", "동사", "い형용사", "な형용사", "부사", "조사", "문형", "표현", "인사말", "의문사", "지시어", "접속사", "조동사"}
PUNCT = re.compile(r"[\s、。,.!?！？・「」『』（）()~〜…ー‐-]")
plain = lambda s: RX.sub(r"\1", s)
norm = lambda s: PUNCT.sub("", plain(s))

def ruby_ok(s):
    if not (s.count("[") == s.count("]") == s.count("|")):
        return False
    return all(re.fullmatch(r"[ぁ-ゖー]+", r) for _, r in RX.findall(s))

ids = [l.strip() for l in open(sys.argv[1]) if l.strip()]
data = json.load(open(sys.argv[2], encoding="utf-8"))
P = {x["id"]: x for x in json.load(open("data/phrases.json", encoding="utf-8"))["phrases"]}
err = []

def check(where, sentence, d):
    if not isinstance(d, dict) or not d.get("parts") or not d.get("build"):
        err.append(f"{where}: parts/build 없음"); return
    if not ruby_ok(d["build"]): err.append(f"{where}: build 후리가나 형식")
    for i, pt in enumerate(d["parts"]):
        w = f"{where} part{i}"
        if not pt.get("ja") or not pt.get("pos") or not pt.get("meaning"):
            err.append(f"{w}: ja/pos/meaning 필요")
        if pt.get("pos") not in POS: err.append(f"{w}: 품사 '{pt.get('pos')}'")
        for k in ("ja", "base", "how", "meaning"):
            if k in pt and not ruby_ok(pt[k]): err.append(f"{w}: {k} 후리가나 형식 → {pt[k]}")
    joined = norm("".join(pt.get("ja", "") for pt in d["parts"]))
    if joined != norm(sentence):
        err.append(f"{where}: parts를 이으면 「{joined}」 ≠ 문장 「{norm(sentence)}」")

for i in ids:
    if i not in data: err.append(f"{i}: 없음"); continue
    p, e = P[i], data[i]
    check(f"{i} 정답", p["answer"], e.get("detail"))
    sims = e.get("similar") or []
    if len(sims) != len(p.get("similar", [])): err.append(f"{i}: similar 개수 {len(sims)}")
    for k, (s, d) in enumerate(zip(p.get("similar", []), sims)):
        check(f"{i} 비슷{k+1}", s["ja"], d)
extra = set(data) - set(ids)
if extra: err.append(f"목록에 없는 id: {sorted(extra)[:5]}")
print(f"검사 {len(ids)}문제: " + ("OK" if not err else f"{len(err)}건"))
for x in err[:60]: print(" -", x)
sys.exit(1 if err else 0)
