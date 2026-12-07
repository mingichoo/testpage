// にほんご 말하기 퀴즈 서버 (Cloudflare Worker · 무료 요금제로 동작)
//   GET  /       : 연결 확인 ("nihongo-server OK")
//   POST /stt    : 녹음(wav) → 일본어 받아쓰기 (Workers AI Whisper)            → {text}
//                  ?hint=단어들 : 이 문제에 나올 만한 단어를 힌트로 줘서 짧은 말도 정확히
//   POST /explain : {said, situation} → 내가 말한 문장 분석 {parts:[{ja,base,pos,meaning,how}], build}
//   GET  /tts?text=… : 녹음 파일이 없는 문장을 일본어 음성(mp3)으로 (Workers AI MeloTTS)
//   POST /grade  : {situation, answer, translation, similar, said} → 회화로 통하는지 채점
//                  → {score, understood, feedback, better}
// Workers AI 바인딩(이름 AI)만 있으면 무료로 동작합니다. (하루 무료 사용량을 넘으면 그날은 멈출 뿐 요금은 없음)
// 선택: 비밀 값 ANTHROPIC_API_KEY를 넣으면 채점만 Claude(유료)로 합니다.
// 설정 방법: tools/grader/README.md

const STT_MODEL = '@cf/openai/whisper-large-v3-turbo';
const LLM_MODEL = '@cf/meta/llama-3.3-70b-instruct-fp8-fast';
const CLAUDE_MODEL = 'claude-haiku-5-5';
const TTS_MODEL = '@cf/myshell-ai/melotts';

const prompt = p => `일본어를 배우는 한국인이 아래 상황에서 일본어로 말했습니다. 음성 인식으로 받아 적은 문장이라 한자·가나 표기 차이, 문장부호, 사소한 인식 오류는 감점하지 마세요.
상황(한국어): ${p.situation}
모범 답안: ${p.answer} (${p.translation})${p.similar ? `\n이것도 자연스러운 표현: ${p.similar}` : ''}
학습자가 말한 문장: ${p.said}

일본인이 이 상황에서 들었을 때 뜻이 통하는지, 상황에 맞고 자연스러운지 판단하세요.
모범 답안과 표현이 달라도 뜻이 통하고 자연스러우면 높은 점수를 주세요. 반말·존댓말은 상황에 어울리면 괜찮습니다.
상황과 전혀 다른 말이면 낮은 점수를 주세요.
반드시 아래 형식의 JSON 하나만 답하세요. feedback은 반드시 한국어로 쓰세요.
{"score": 0~100 정수 (70 이상 = 실제 회화에서 그대로 써도 됨), "understood": true 또는 false (뜻이 통하는지), "feedback": "한국어 1~2문장: 잘한 점이나 고칠 점", "better": "이 상황에 자연스러운 일본어 한 문장", "meaning": "학습자가 말한 문장의 한국어 해석 (말한 그대로, 자연스러운 한국어로)"}`;

const clip = (v, n) => String(v ?? '').slice(0, n);

const explainPrompt = p => `한국인 일본어 학습자가 아래 상황에서 말한 일본어 문장을 학습자용으로 분석하세요.
상황(한국어): ${p.situation}
문장: ${p.said}

문장을 앞에서부터 의미 단위(단어·활용형·조사·문형)로 나누고, 각 부분을 설명하세요.
- parts를 순서대로 이어 붙이면 원래 문장(문장부호 제외)이 되어야 합니다. 문장부호는 넣지 마세요.
- ja: 문장에 나온 그대로 (후리가나 없이)
- base: 기본형(사전형). 문장 속 형태와 다를 때만.
- pos: 명사, 대명사, 동사, い형용사, な형용사, 부사, 조사, 조동사, 문형, 표현, 인사말, 의문사, 지시어, 접속사 중 하나
- meaning: 이 문장에서의 짧은 한국어 뜻
- how: 형태가 바뀌었을 때만. 기본형에서 어떻게 바뀌었는지 단계로 (예: 食べる → て형 食べて + いる(진행) → 회화체 축약 食べてる). 활용 이름: ます형, て형, た형(과거), ない형(부정), 가능형, 의지형, 명령형, 수동형, 사역형, 가정형(ば형), 존경어, 겸양어, 정중형, 축약
- build: 부분들이 합쳐져 어떤 뜻·뉘앙스의 문장이 되는지 한국어 1~2문장 (반말/존댓말, 문법이 어색하면 그 점도)
정확하지 않은 설명보다 짧고 정확한 설명이 낫습니다. 모든 설명은 한국어로.
JSON 하나만 답하세요: {"parts":[{"ja":"","base":"","pos":"","meaning":"","how":""}],"build":""}`;

function parseExplain(text) {
  const m = String(text || '').match(/\{[\s\S]*\}/);
  const o = JSON.parse(m ? m[0] : text);
  const parts = (Array.isArray(o.parts) ? o.parts : []).slice(0, 24).map(x => ({ ja: clip(x.ja, 40), base: clip(x.base, 40), pos: clip(x.pos, 10), meaning: clip(x.meaning, 80), how: clip(x.how, 160) })).filter(x => x.ja);
  if (!parts.length) throw new Error('no parts');
  return { parts, build: clip(o.build, 300) };
}

async function explain(req, env) {
  const p = await req.json();
  const input = { said: clip(p.said, 200), situation: clip(p.situation, 200) };
  if (!input.said.trim()) throw Object.assign(new Error('empty'), { status: 400 });
  const out = await env.AI.run(env.LLM_MODEL || LLM_MODEL, {
    messages: [
      { role: 'system', content: '당신은 한국인에게 일본어 문법을 가르치는 선생님입니다. 요청한 JSON만 출력합니다.' },
      { role: 'user', content: explainPrompt(input) },
    ],
    max_tokens: 1200, temperature: 0.1,
  });
  return parseExplain(typeof out.response === 'string' ? out.response : JSON.stringify(out.response ?? out));
}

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
  return { score, understood: o.understood !== false && o.understood !== 'false', feedback: clip(o.feedback, 300), better: clip(o.better, 120), meaning: clip(o.meaning, 200) };
}

async function stt(req, env, url) {
  const hint = clip(url.searchParams.get('hint'), 200);
  const buf = await req.arrayBuffer();
  if (buf.byteLength < 1000) return { text: '' };
  if (buf.byteLength > 4_000_000) throw Object.assign(new Error('too large'), { status: 413 });
  const audio = b64(buf);
  let out;
  try { out = await env.AI.run(env.STT_MODEL || STT_MODEL, { audio, language: 'ja', task: 'transcribe', ...(hint ? { initial_prompt: hint } : {}) }); }
  catch (e0) { try { out = await env.AI.run(env.STT_MODEL || STT_MODEL, { audio, language: 'ja', task: 'transcribe' }); } catch (e) {
    try { out = await env.AI.run(env.STT_MODEL || STT_MODEL, { audio }); } // 옵션을 못 받는 경우
    catch (e2) { out = await env.AI.run('@cf/openai/whisper', { audio: [...new Uint8Array(buf)] }); } // 예전 모델
  } }
  return { text: clip((out && (out.text ?? (out.result && out.result.text))) || '', 300).trim() };
}

async function tts(url, env) {
  const text = clip(url.searchParams.get('text'), 200).trim();
  if (!text) throw Object.assign(new Error('empty'), { status: 400 });
  let out = null, last = null;
  for (const lang of ['jp', 'ja']) { // MeloTTS 일본어 코드
    try { out = await env.AI.run(env.TTS_MODEL || TTS_MODEL, { prompt: text, lang }); if (out) break; } catch (e) { last = e; }
  }
  if (!out) throw last || new Error('tts failed');
  if (out instanceof ReadableStream) return new Uint8Array(await new Response(out).arrayBuffer());
  if (out instanceof ArrayBuffer) return new Uint8Array(out);
  if (out instanceof Uint8Array) return out;
  if (out.audio) return Uint8Array.from(atob(out.audio), c => c.charCodeAt(0));
  throw new Error('unknown tts output');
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
    const url = new URL(req.url), path = url.pathname.replace(/\/+$/, '') || '/';
    if (req.method === 'OPTIONS') return new Response(null, { headers: cors });
    if (req.method === 'GET' && path === '/tts') {
      if (!allowed.includes(origin)) return new Response('forbidden', { status: 403, headers: cors });
      try { return new Response(await tts(url, env), { headers: { ...cors, 'Content-Type': 'audio/mpeg', 'Cache-Control': 'public, max-age=604800' } }); }
      catch (e) { return new Response(String(e && e.message || e), { status: e && e.status || 502, headers: cors }); }
    }
    if (req.method === 'GET') return new Response(env.AI ? 'nihongo-server OK' : 'nihongo-server: Workers AI 바인딩(AI)이 없어요', { headers: { ...cors, 'Content-Type': 'text/plain; charset=utf-8' } });
    if (req.method !== 'POST' || !allowed.includes(origin)) return new Response('forbidden', { status: 403, headers: cors });
    if (!env.AI && !(path !== '/stt' && env.ANTHROPIC_API_KEY)) return new Response('no AI binding', { status: 500, headers: cors });
    try {
      const body = path === '/stt' ? await stt(req, env, url) : path === '/explain' ? await explain(req, env) : await grade(req, env); // '/'도 채점 (예전 주소 호환)
      return Response.json(body, { headers: cors });
    } catch (e) {
      return new Response(String(e && e.message || e), { status: e && e.status || 502, headers: cors });
    }
  },
};
