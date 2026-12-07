// にほんご 말하기 퀴즈 서버 (Cloudflare Worker · 무료 요금제로 동작)
//   GET  /       : 연결 확인 ("nihongo-server OK")
//   POST /stt    : 녹음(wav) → 일본어 받아쓰기 (Workers AI Whisper)            → {text}
//   POST /grade  : {situation, answer, translation, similar, said} → 회화로 통하는지 채점
//                  → {score, understood, feedback, better}
// Workers AI 바인딩(이름 AI)만 있으면 무료로 동작합니다. (하루 무료 사용량을 넘으면 그날은 멈출 뿐 요금은 없음)
// 선택: 비밀 값 ANTHROPIC_API_KEY를 넣으면 채점만 Claude(유료)로 합니다.
// 설정 방법: tools/grader/README.md

const STT_MODEL = '@cf/openai/whisper-large-v3-turbo';
const LLM_MODEL = '@cf/meta/llama-3.3-70b-instruct-fp8-fast';
const CLAUDE_MODEL = 'claude-haiku-5-5';

const prompt = p => `일본어를 배우는 한국인이 아래 상황에서 일본어로 말했습니다. 음성 인식으로 받아 적은 문장이라 한자·가나 표기 차이, 문장부호, 사소한 인식 오류는 감점하지 마세요.
상황(한국어): ${p.situation}
모범 답안: ${p.answer} (${p.translation})${p.similar ? `\n이것도 자연스러운 표현: ${p.similar}` : ''}
학습자가 말한 문장: ${p.said}

일본인이 이 상황에서 들었을 때 뜻이 통하는지, 상황에 맞고 자연스러운지 판단하세요.
모범 답안과 표현이 달라도 뜻이 통하고 자연스러우면 높은 점수를 주세요. 반말·존댓말은 상황에 어울리면 괜찮습니다.
상황과 전혀 다른 말이면 낮은 점수를 주세요.
반드시 아래 형식의 JSON 하나만 답하세요. feedback은 반드시 한국어로 쓰세요.
{"score": 0~100 정수 (70 이상 = 실제 회화에서 그대로 써도 됨), "understood": true 또는 false (뜻이 통하는지), "feedback": "한국어 1~2문장: 잘한 점이나 고칠 점", "better": "이 상황에 자연스러운 일본어 한 문장"}`;

const clip = (v, n) => String(v ?? '').slice(0, n);

function b64(buf) {
  const u = new Uint8Array(buf); let s = '';
  for (let i = 0; i < u.length; i += 0x8000) s += String.fromCharCode.apply(null, u.subarray(i, i + 0x8000));
  return btoa(s);
}

function parseGrade(text) {
  const m = String(text || '').match(/\{[\s\S]*\}/);
  const o = JSON.parse(m ? m[0] : text);
  const score = Math.max(0, Math.min(100, Math.round(Number(o.score))));
  if (!Number.isFinite(score)) throw new Error('bad score');
  return { score, understood: o.understood !== false && o.understood !== 'false', feedback: clip(o.feedback, 300), better: clip(o.better, 120) };
}

async function stt(req, env) {
  const buf = await req.arrayBuffer();
  if (buf.byteLength < 1000) return { text: '' };
  if (buf.byteLength > 4_000_000) throw Object.assign(new Error('too large'), { status: 413 });
  const audio = b64(buf);
  let out;
  try { out = await env.AI.run(env.STT_MODEL || STT_MODEL, { audio, language: 'ja', task: 'transcribe' }); }
  catch (e) {
    try { out = await env.AI.run(env.STT_MODEL || STT_MODEL, { audio }); } // 옵션을 못 받는 경우
    catch (e2) { out = await env.AI.run('@cf/openai/whisper', { audio: [...new Uint8Array(buf)] }); } // 예전 모델
  }
  return { text: clip((out && (out.text ?? (out.result && out.result.text))) || '', 300).trim() };
}

async function grade(req, env) {
  const p = await req.json();
  const input = { situation: clip(p.situation, 200), answer: clip(p.answer, 120), translation: clip(p.translation, 120), similar: clip(p.similar, 200), said: clip(p.said, 200) };
  if (!input.said.trim()) throw Object.assign(new Error('empty'), { status: 400 });
  if (env.ANTHROPIC_API_KEY) { // 선택: Claude로 채점 (유료)
    const r = await fetch('https://api.anthropic.com/v1/messages', {
      method: 'POST',
      headers: { 'x-api-key': env.ANTHROPIC_API_KEY, 'anthropic-version': '2023-06-01', 'content-type': 'application/json' },
      body: JSON.stringify({ model: env.CLAUDE_MODEL || CLAUDE_MODEL, max_tokens: 400, messages: [{ role: 'user', content: prompt(input) }] }),
    });
    if (!r.ok) throw Object.assign(new Error('upstream ' + r.status), { status: 502 });
    const j = await r.json();
    return parseGrade((j.content || []).map(c => c.text || '').join(''));
  }
  const out = await env.AI.run(env.LLM_MODEL || LLM_MODEL, {
    messages: [
      { role: 'system', content: '당신은 한국인 학습자의 일본어 회화를 채점하는 일본어 선생님입니다. 요청한 JSON만 출력합니다.' },
      { role: 'user', content: prompt(input) },
    ],
    max_tokens: 400, temperature: 0.2,
  });
  const text = typeof out.response === 'string' ? out.response : JSON.stringify(out.response ?? out);
  return parseGrade(text);
}

export default {
  async fetch(req, env) {
    const allowed = (env.ALLOWED_ORIGINS || 'https://mingichoo.github.io').split(',').map(s => s.trim());
    const origin = req.headers.get('Origin') || '';
    const cors = {
      'Access-Control-Allow-Origin': allowed.includes(origin) ? origin : allowed[0],
      'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
      'Access-Control-Allow-Headers': 'Content-Type',
      'Vary': 'Origin',
    };
    const path = new URL(req.url).pathname.replace(/\/+$/, '') || '/';
    if (req.method === 'OPTIONS') return new Response(null, { headers: cors });
    if (req.method === 'GET') return new Response(env.AI ? 'nihongo-server OK' : 'nihongo-server: Workers AI 바인딩(AI)이 없어요', { headers: { ...cors, 'Content-Type': 'text/plain; charset=utf-8' } });
    if (req.method !== 'POST' || !allowed.includes(origin)) return new Response('forbidden', { status: 403, headers: cors });
    if (!env.AI && !(path !== '/stt' && env.ANTHROPIC_API_KEY)) return new Response('no AI binding', { status: 500, headers: cors });
    try {
      const body = path === '/stt' ? await stt(req, env) : await grade(req, env); // '/'도 채점 (예전 주소 호환)
      return Response.json(body, { headers: cors });
    } catch (e) {
      return new Response(String(e && e.message || e), { status: e && e.status || 502, headers: cors });
    }
  },
};
