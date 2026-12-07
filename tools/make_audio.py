#!/usr/bin/env python3
"""data/*.json 의 일본어(단어·예문·회화 보기)를 Nanami 음성 mp3로 만들어 audio/ 에 저장.
이미 있는 파일은 건너뛰므로 새 콘텐츠만 추가 녹음된다. GitHub Actions(tts-build)에서 자동 실행.
로컬 실행: pip install edge-tts && python3 tools/make_audio.py
"""
import asyncio, hashlib, json, os, re, subprocess

VOICE, RATE = 'ja-JP-NanamiNeural', '-10%'
RX = re.compile(r'\[([^|\]]+)\|[^\]]+\]')
plain = lambda s: RX.sub(r'\1', s)
VER = 'v2'  # 바꾸면 전체 재녹음 (v2: 앞뒤 무음 제거)
# 파일명 = 키 + 녹음 원문 → 원문(읽기)을 고치면 그 파일만 자동 재녹음
fname = lambda key, src: hashlib.sha1((VER + key + '\x00' + src).encode()).hexdigest()[:12] + '.mp3'
kana = lambda s: RX.sub(lambda m: m.group(0).split('|')[1][:-1], s)  # [漢字|かな] → かな
TEST = 'こんにちは。にほんごの べんきょうを はじめましょう。'
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ADIR = os.path.join(ROOT, 'audio')

def items():
    words = json.load(open(os.path.join(ROOT, 'data/words.json')))
    ph = json.load(open(os.path.join(ROOT, 'data/phrases.json')))
    ph = ph['phrases'] if isinstance(ph, dict) else ph
    out = {TEST: TEST}
    for w in words:
        # 단어는 한자만 주면 음독으로 잘못 읽는 경우가 있어(次→じ) 읽기(かな)로 녹음
        kj = plain(w.get('furigana') or w['kanji'])
        out[w['kana']] = w['kana']
        out[kj] = w['kana']             # 해설 단어 탭용
        for e in w.get('examples', []):
            k = plain(e['ja']); out.setdefault(k, k)
    for p in ph:
        for o in p['options']:
            k = plain(o); out.setdefault(k, k)
        for e in p.get('similar', []):
            k = plain(e['ja']); out.setdefault(k, k)
        for v in p.get('vocab', []):
            k = plain(v['word']); out[k] = kana(v['word'])
    return out

async def rec(sem, key, src):
    import edge_tts
    path = os.path.join(ADIR, fname(key, src))
    async with sem:
        for t in range(4):
            try:
                raw = path + '.raw.mp3'
                await edge_tts.Communicate(src, VOICE, rate=RATE).save(raw)
                # 앞 무음을 30ms만 남기고 잘라 반응을 빠르게, 끝 무음도 정리
                af = ('silenceremove=start_periods=1:start_threshold=-50dB:start_silence=0.03,'
                      'areverse,silenceremove=start_periods=1:start_threshold=-50dB:start_silence=0.12,areverse')
                subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-i', raw, '-af', af, '-ac', '1', '-b:a', '48k', path], check=True)
                os.remove(raw)
                if os.path.getsize(path) > 500: return True
            except Exception as e:
                print('retry', key, e)
            await asyncio.sleep(2 * (t + 1))
    if os.path.exists(path): os.remove(path)
    print('FAILED', key); return False

async def main():
    os.makedirs(ADIR, exist_ok=True)
    todo = items()
    need = {k: v for k, v in todo.items() if not os.path.exists(os.path.join(ADIR, fname(k, v)))}
    print(f'{len(todo)} clips, {len(need)} to record')
    sem = asyncio.Semaphore(4)
    await asyncio.gather(*(rec(sem, k, v) for k, v in need.items()))
    idx = {k: fname(k, todo[k]) for k in sorted(todo) if os.path.exists(os.path.join(ADIR, fname(k, todo[k])))}
    keep = set(idx.values())
    for f in os.listdir(ADIR):  # 더 이상 안 쓰는 옛 파일 정리
        if f.endswith('.mp3') and f not in keep: os.remove(os.path.join(ADIR, f))
    json.dump(idx, open(os.path.join(ADIR, 'index.json'), 'w'), ensure_ascii=False, separators=(',', ':'))
    print('index.json:', len(idx), '/', len(todo))

if __name__ == '__main__': asyncio.run(main())
