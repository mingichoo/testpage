# 말하기 퀴즈 무료 서버 만들기 (Cloudflare · 약 10분)

서버를 연결하면 말하기 퀴즈가 이렇게 바뀝니다.

- 아이폰 음성 인식 대신 **앱이 직접 녹음**하고, 서버가 **일본어로 받아 적어요** (Whisper). 무음 모드에서도 돼요.
- 정답이 아닌 **하고 싶은 말을 해도**, 서버의 AI가 그 상황에서 **뜻이 통하는지·자연스러운지** 채점하고 고칠 점과 더 자연스러운 표현을 알려 줘요.
- **무료**예요. Cloudflare 무료 요금제는 카드 등록이 필요 없고, 하루 무료 사용량(Workers AI 하루 10,000 뉴런 = 받아쓰기+채점 약 150~200번)을 넘으면 그날은 채점이 멈출 뿐 요금이 나가지 않아요. 한국 시간 오전 9시에 다시 채워져요.

## 1. Cloudflare 가입
1. https://dash.cloudflare.com/sign-up 에서 이메일과 비밀번호로 가입합니다. (카드 등록 없음)
2. 받은 메일에서 이메일 인증을 누릅니다.

## 2. Worker(서버) 만들기
1. 왼쪽 메뉴에서 **Workers & Pages**(또는 **Compute → Workers**)를 누릅니다.
2. **Create**(만들기) → **Start with Hello World!** → 이름을 `nihongo`로 바꾸고 **Deploy**(배포)를 누릅니다.
   - 처음이면 `workers.dev` 주소에 쓸 이름을 정하라고 할 수 있어요. 아무 영문 이름이나 정하면 됩니다.

## 3. 코드 붙여 넣기
1. 방금 만든 Worker 화면에서 **Edit code**(코드 편집)를 누릅니다.
2. 왼쪽 편집기의 기존 코드를 **모두 지우고**, 이 폴더의 `worker.js` 내용을 **전부 복사해 붙여 넣습니다.**
   - GitHub에서 https://github.com/mingichoo/testpage/blob/main/tools/grader/worker.js 를 열고 오른쪽 위 **복사 버튼**(Copy raw file)을 누르면 한 번에 복사돼요.
3. 오른쪽 위 **Deploy**(배포)를 누릅니다.

## 4. Workers AI 연결 (중요)
1. Worker 화면으로 돌아가 **Settings**(설정) → **Bindings**(바인딩) → **Add**(추가)를 누릅니다.
2. **Workers AI**를 고르고, Variable name(변수 이름)에 정확히 `AI` 라고 넣고 저장(**Add Binding** / **Deploy**)합니다.

## 5. 주소 확인
1. Worker 화면 위쪽의 주소(예: `https://nihongo.내이름.workers.dev`)를 복사합니다.
2. 그 주소를 Safari에서 열어 **`nihongo-server OK`** 가 보이면 성공입니다.
   - `Workers AI 바인딩(AI)이 없어요`가 보이면 4번을 다시 확인해 주세요.

## 6. 앱에 연결
웹앱 → 설정(톱니바퀴) → **말하기 퀴즈 · 무료 서버 → 서버 주소**에 붙여 넣고 → **연결 확인**을 누릅니다.
"연결됐어요!"가 나오면 말하기 퀴즈에서 마이크를 눌러 보세요.

## 참고
- 서버는 `https://mingichoo.github.io`에서 온 요청만 받습니다.
- 받아쓰기 모델: `@cf/openai/whisper-large-v3-turbo`, 채점 모델: `@cf/meta/llama-3.3-70b-instruct-fp8-fast`
  (Worker 설정의 Variables에 `STT_MODEL`, `LLM_MODEL`을 넣으면 바꿀 수 있어요)
- 선택: 비밀 값 `ANTHROPIC_API_KEY`를 넣으면 채점만 Claude로 해요 (유료, 1회 1~2원). 넣지 않으면 전부 무료.
