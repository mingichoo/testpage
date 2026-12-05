#!/usr/bin/env python3
"""data/*.json 의 일본어(단어·예문·회화 보기)를 Nanami 음성 mp3로 만들어 audio/ 에 저장.
이미 있는 파일은 건너뛰므로 새 콘텐츠만 추가 녹음된다. GitHub Actions(tts-build)에서 자동 실행.
로컬 실행: pip install edge-tts && python3 tools/make_audio.py
"""
import asyncio, hashlib, json, os, re

VOICE, RATE = 'ja-JP-NanamiNeural', '-10%'
RX = re.compile(r'\[([^|\]]+)\|[^\]]+\]')
plain = lambda s: RX.sub(r'\1', s)
fname = lambda key: hashlib.sha1(key.encode()).hexdigest()[:12] + '.mp3'
TEST = 'こんにちは。にほんごの べんきょうを はじめましょう。'
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ADIR = os.path.join(ROOT, 'audio')

def items():
    words = json.load(open(os.path.join(ROOT, 'data/words.json')))
    ph = json.load(open(os.path.join(ROOT, 'data/phrases.json')))
    ph = ph['phrases'] if isinstance(ph, dict) else ph
    out = {TEST: TEST}
    for w in words:
        kj = plain(w.get('furigana') or w['kanji'])
        out.setdefault(w['kana'], kj)  # 키=읽기, 녹음=한자 표기(억양 정확)
        out.setdefault(kj, kj)          # 해설 단어 탭용
        for e in w.get('examples', []):
            k = plain(e['ja']); out.setdefault(k, k)
    for p in ph:
        for o in p['options']:
            k = plain(o); out.setdefault(k, k)
        for v in p.get('vocab', []):
            k = plain(v['word']); out.setdefault(k, k)
    return out

async def rec(sem, key, src):
    import edge_tts
    path = os.path.join(ADIR, fname(key))
    async with sem:
        for t in range(4):
            try:
                await edge_tts.Communicate(src, VOICE, rate=RATE).save(path)
                if os.path.getsize(path) > 500: return True
            except Exception as e:
                print('retry', key, e)
            await asyncio.sleep(2 * (t + 1))
    if os.path.exists(path): os.remove(path)
    print('FAILED', key); return False

async def main():
    os.makedirs(ADIR, exist_ok=True)
    todo = items()
    need = {k: v for k, v in todo.items() if not os.path.exists(os.path.join(ADIR, fname(k)))}
    print(f'{len(todo)} clips, {len(need)} to record')
    sem = asyncio.Semaphore(4)
    await asyncio.gather(*(rec(sem, k, v) for k, v in need.items()))
    idx = {k: fname(k) for k in sorted(todo) if os.path.exists(os.path.join(ADIR, fname(k)))}
    json.dump(idx, open(os.path.join(ADIR, 'index.json'), 'w'), ensure_ascii=False, separators=(',', ':'))
    print('index.json:', len(idx), '/', len(todo))

if __name__ == '__main__': asyncio.run(main())
