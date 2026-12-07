# 말하기 퀴즈 AI 채점 서버 만들기

말하기 퀴즈는 서버 없이도 **정답 문장과 글자 비교**로 채점합니다.
아래 서버를 만들어 주소를 앱 설정에 넣으면 **AI 판정**(뜻이 통하는지, 자연스러운지, 더 나은 표현)이 함께 나옵니다.

AI 키를 웹앱에 직접 넣으면 누구나 볼 수 있어서, 키를 숨겨 주는 작은 중계 서버(Cloudflare Worker, 무료 등급)를 씁니다.
채점 1번에 드는 비용은 아주 적습니다(Claude Haiku 기준 1원 안팎).

## 1. Anthropic API 키 만들기
1. https://console.anthropic.com 에 가입하고 결제 수단을 등록합니다.
2. **API Keys → Create Key**로 키를 만들고 복사해 둡니다 (`sk-ant-...`).
3. 필요하면 **Limits**에서 월 사용 한도를 낮게(예: 5달러) 걸어 둡니다.

## 2. Cloudflare Worker 만들기
1. https://dash.cloudflare.com 에 가입합니다 (무료).
2. **Workers & Pages → Create → Create Worker** → 이름 예: `nihongo-grader` → **Deploy**.
3. **Edit code**를 눌러 기본 코드를 모두 지우고 이 폴더의 `worker.js` 내용을 붙여 넣은 뒤 **Deploy**.
4. Worker의 **Settings → Variables and Secrets → Add**
   - 종류 **Secret**, 이름 `ANTHROPIC_API_KEY`, 값: 1번에서 복사한 키
   - (선택) 종류 **Text**, 이름 `ALLOWED_ORIGINS`, 값: `https://mingichoo.github.io` (기본값과 같음. 다른 주소에서도 쓰려면 쉼표로 추가)
5. Worker 주소를 복사합니다 (예: `https://nihongo-grader.아이디.workers.dev`).

## 3. 앱에 연결
웹앱 → 설정 → **말하기 퀴즈 · AI 채점 → 채점 서버 주소**에 Worker 주소를 붙여 넣으면 끝입니다.
비우면 다시 글자 비교만으로 채점합니다.

## 참고
- 서버는 `https://mingichoo.github.io`에서 온 요청만 받습니다. 브라우저 밖에서 이 검사를 흉내 낼 수는 있으니, 1번의 월 사용 한도를 꼭 걸어 두세요.
- 모델을 바꾸려면 Worker 변수 `MODEL`(Text)을 추가합니다. 기본값은 `claude-haiku-5-5`.
