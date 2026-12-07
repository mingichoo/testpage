// にほんご 말하기 퀴즈 AI 채점 서버 (Cloudflare Worker)
// 웹앱이 보낸 {situation, answer, translation, said}를 Claude에게 보내고
// {score, understood, feedback, better}를 돌려준다. API 키는 Worker의 비밀 값(ANTHROPIC_API_KEY)에만 둔다.
// 설정 방법: tools/grader/README.md

const MODEL = 'claude-haiku-5-5';

const prompt = p => `일본어를 배우는 한국인이 아래 상황에서 일본어로 말했습니다. 음성 인식으로 받아 적은 문장이라 한자·가나 표기 차이, 문장부호, 사소한 인식 오류는 감점하지 마세요.
상황(한국어): ${p.situation}
모범 답안: ${p.answer} (${p.translation})${p.similar ? `\n이것도 자연스러운 표현: ${p.similar}` : ''}
학습자가 말한 문장: ${p.said}
일본인이 이 상황에서 들었을 때 뜻이 통하는지, 상황에 맞고 자연스러운지 판단하세요. 모범 답안과 표현이 달라도 뜻이 통하고 자연스러우면 높은 점수를 주세요. 반말·존댓말은 상황에 어울리면 괜찮습니다.
JSON만 답하세요: {"score": 0~100 정수 (70 이상 = 실제 회화에서 그대로 써도 됨), "understood": true 또는 false (뜻이 통하는지), "feedback": "한국어 1~2문장: 잘한 점이나 고칠 점", "better": "이 상황에 자연스러운 일본어 한 문장 (학습자 문장을 고친 것 또는 모범 답안)"}`;

const clip = (v, n) => String(v ?? '').slice(0, n);

export default {
  async fetch(req, env) {
    const allowed = (env.ALLOWED_ORIGINS || 'https://mingichoo.github.io').split(',').map(s => s.trim());
    const origin = req.headers.get('Origin') || '';
    const cors = {
      'Access-Control-Allow-Origin': allowed.includes(origin) ? origin : allowed[0],
      'Access-Control-Allow-Methods': 'POST, OPTIONS',
      'Access-Control-Allow-Headers': 'Content-Type',
      'Vary': 'Origin',
    };
    if (req.method === 'OPTIONS') return new Response(null, { headers: cors });
    if (req.method !== 'POST' || !allowed.includes(origin)) return new Response('forbidden', { status: 403, headers: cors });

    let p;
    try { p = await req.json(); } catch { return new Response('bad json', { status: 400, headers: cors }); }
    const input = { situation: clip(p.situation, 200), answer: clip(p.answer, 120), translation: clip(p.translation, 120), similar: clip(p.similar, 200), said: clip(p.said, 200) };
    if (!input.said.trim()) return new Response('empty', { status: 400, headers: cors });

    const r = await fetch('https://api.anthropic.com/v1/messages', {
      method: 'POST',
      headers: { 'x-api-key': env.ANTHROPIC_API_KEY, 'anthropic-version': '2023-06-01', 'content-type': 'application/json' },
      body: JSON.stringify({ model: env.MODEL || MODEL, max_tokens: 400, messages: [{ role: 'user', content: prompt(input) }] }),
    });
    if (!r.ok) return new Response('upstream ' + r.status, { status: 502, headers: cors });
    const j = await r.json();
    const text = (j.content || []).map(c => c.text || '').join('');
    const m = text.match(/\{[\s\S]*\}/);
    let out;
    try { out = JSON.parse(m ? m[0] : text); } catch { return new Response('bad answer', { status: 502, headers: cors }); }
    const score = Math.max(0, Math.min(100, Math.round(Number(out.score))));
    if (!Number.isFinite(score)) return new Response('bad score', { status: 502, headers: cors });
    return Response.json({ score, understood: out.understood !== false, feedback: clip(out.feedback, 300), better: clip(out.better, 120) }, { headers: cors });
  },
};
