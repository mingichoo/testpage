// 매일 오전 10시(한국 시간) 오늘의 회화 표현 알림 보내기 — GitHub Actions에서 실행
// 필요한 값: GitHub 저장소 Secrets의 PUSH_CONFIG (웹앱 설정 > 알림 켜기에서 복사한 값)
import fs from 'node:fs';
import webpush from 'web-push';

const raw = process.env.PUSH_CONFIG;
if (!raw) {
  console.log('PUSH_CONFIG 시크릿이 없어서 알림을 보내지 않았어요. 웹앱 설정에서 알림을 켜고 값을 등록해 주세요.');
  process.exit(0);
}
const cfg = JSON.parse(raw);
const { phrases } = JSON.parse(fs.readFileSync('data/phrases.json', 'utf8'));

// 앱의 '오늘의 회화 표현'과 같은 계산 (한국 시간 오전 10시에 하루가 바뀜, 하루 3개)
const k = new Date(Date.now() + (9 - 10) * 3600 * 1000);
const day = Math.floor(Date.UTC(k.getUTCFullYear(), k.getUTCMonth(), k.getUTCDate()) / 864e5);
const sorted = phrases.slice().sort((a, b) => (a.id < b.id ? -1 : 1));
const N = 3, picks = [];
for (let i = 0; picks.length < Math.min(N, sorted.length) && i < N * 10; i++) { const p = sorted[((day * N + i) * 37) % sorted.length]; if (!picks.includes(p)) picks.push(p); }
const plain = s => s.replace(/\[([^|\]]+)\|([^\]]+)\]/g, '$1');

const payload = JSON.stringify({
  title: '오늘의 회화 표현 3개',
  body: picks.map(p => `${plain(p.answer)} — ${(p.translations || {})[p.answer] || ''}`).join('\n'),
  url: './'
});

webpush.setVapidDetails('https://mingichoo.github.io/testpage/', cfg.publicKey, cfg.privateKey);
const subs = Array.isArray(cfg.subscriptions) ? cfg.subscriptions : [cfg.subscription];
let ok = 0;
for (const s of subs) {
  try {
    await webpush.sendNotification(s, payload, { TTL: 6 * 3600 });
    ok++;
  } catch (err) {
    console.error('보내기 실패:', err.statusCode, err.body || err.message);
  }
}
console.log(`보냄 ${ok}/${subs.length}: ${picks.map(p => plain(p.answer)).join(' / ')}`);
if (ok === 0) process.exit(1);
