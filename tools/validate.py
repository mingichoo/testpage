"""문제 데이터 검사: python3 tools/validate.py
data/phrases.json, data/words.json 형식이 앱에서 깨지지 않는지 확인합니다.
문제가 있으면 내용을 출력하고 종료 코드 1로 끝납니다.
"""
import json
import re
import sys
from collections import Counter

RX = re.compile(r"\[([^|\]]+)\|([^\]]+)\]")
LEVELS = {"N5", "N4", "N3"}
POS = {"명사", "대명사", "동사", "い형용사", "な형용사", "부사", "조사", "문형", "표현", "인사말", "의문사", "지시어", "접속사"}
CATS = {None, "여행", "이자카야", "친구", "연인", "일상"}
errors = []


def plain(s):
    return RX.sub(r"\1", s)


def check_ruby(s, where):
    if not (s.count("[") == s.count("]") == s.count("|")):
        errors.append(f"{where}: 후리가나 괄호가 맞지 않음 → {s}")
    for base, ruby in RX.findall(s):
        if re.search(r"[ぁ-ゖ]", ruby) is None and ruby != base:
            errors.append(f"{where}: 읽기는 히라가나여야 함 → [{base}|{ruby}]")


phr = json.load(open("data/phrases.json", encoding="utf-8"))
words = json.load(open("data/words.json", encoding="utf-8"))

if not isinstance(phr.get("version"), int):
    errors.append("phrases.json: version(숫자)이 없음")

ids = Counter(p["id"] for p in phr["phrases"])
for i, n in ids.items():
    if n > 1:
        errors.append(f"회화 id 중복: {i}")
answers = Counter(plain(p["answer"]) for p in phr["phrases"])
for a, n in answers.items():
    if n > 1:
        errors.append(f"같은 정답 문장이 {n}번 나옴: {a}")

for p in phr["phrases"]:
    w = p.get("id", "?")
    if p.get("level") not in LEVELS:
        errors.append(f"{w}: level은 N5/N4/N3")
    if p.get("category") not in CATS:
        errors.append(f"{w}: category는 여행/이자카야/친구/연인/일상 중 하나(또는 없음)")
    opts = p.get("options", [])
    if len(opts) != 5 or len(set(map(plain, opts))) != 5:
        errors.append(f"{w}: 보기는 서로 다른 5개")
    if p.get("answer") not in opts:
        errors.append(f"{w}: 정답이 보기 안에 없음")
    tr = p.get("translations") or {}
    if set(tr) != set(opts):
        errors.append(f"{w}: translations는 보기 5개 모두에 대한 해석이어야 함")
    if not p.get("vocab"):
        errors.append(f"{w}: vocab(단어 정리)이 비어 있음")
    for v in p.get("vocab", []):
        if v.get("pos") not in POS:
            errors.append(f"{w}: 품사 '{v.get('pos')}'는 목록에 없음 {sorted(POS)}")
        check_ruby(v.get("word", ""), w)
    for s in opts + [p.get("explanation", "")]:
        check_ruby(s, w)
    sims = p.get("similar", [])
    if sims and (len(sims) != 2 or any(not e.get("ja") or not e.get("ko") for e in sims)):
        errors.append(f"{w}: similar는 ja·ko가 있는 표현 2개")
    for d in [p.get("detail")] + [e.get("detail") for e in sims]:
        if d is None: continue
        if not d.get("parts") or not d.get("build"):
            errors.append(f"{w}: detail은 parts·build가 필요")
        for pt in d.get("parts", []):
            if not pt.get("ja") or not pt.get("meaning"):
                errors.append(f"{w}: detail part에 ja·meaning 필요")
            for k in ("ja", "base", "how"):
                if k in pt: check_ruby(pt[k], w)
        check_ruby(d.get("build", ""), w)
    for e in sims:
        check_ruby(e.get("ja", ""), w)
        if plain(e.get("ja", "")) in map(plain, opts):
            errors.append(f"{w}: 비슷한 표현이 보기와 같음 → {plain(e['ja'])}")
    if not p.get("situation") or not p.get("explanation"):
        errors.append(f"{w}: situation/explanation이 비어 있음")

wid = Counter(x["id"] for x in words)
for i, n in wid.items():
    if n > 1:
        errors.append(f"단어 id 중복: {i}")
for k, n in Counter(x["kanji"] for x in words).items():
    if n > 1:
        errors.append(f"같은 단어가 {n}번: {k}")
for m, n in Counter(x["meaning"] for x in words).items():
    if n > 1:
        errors.append(f"뜻이 같은 단어가 {n}개 (퀴즈 보기가 겹침): {m}")
for x in words:
    w = x.get("id", "?")
    if x.get("level") not in LEVELS:
        errors.append(f"{w}: level은 N5/N4/N3")
    if x.get("pos") not in POS:
        errors.append(f"{w}: 품사 '{x.get('pos')}'는 목록에 없음")
    f = x.get("furigana", "")
    check_ruby(f, w)
    if plain(f) != x.get("kanji"):
        errors.append(f"{w}: furigana와 kanji가 다름")
    ex = x.get("examples") or []
    if len(ex) != 2:
        errors.append(f"{w}: 예문은 2개")
    for e in ex:
        check_ruby(e.get("ja", ""), w)
        if not e.get("ko"):
            errors.append(f"{w}: 예문 해석이 비어 있음")

if errors:
    print(f"검사 실패 {len(errors)}건")
    for e in errors[:80]:
        print(" -", e)
    sys.exit(1)
lv = Counter(p["level"] for p in phr["phrases"])
print(f"OK · version {phr['version']} · 회화 {len(phr['phrases'])}개 {dict(lv)} · 단어 {len(words)}개")
