# にほんご — JLPT N5~N3 학습 앱 (SwiftUI)

## 기능
- **레벨 선택**: N5 / N4 / N3 / **전체**(세 레벨을 섞어서 통합 학습)
- **후리가나**: 단어 카드, 퀴즈 질문, 보기, 해설의 모든 한자 위에 읽는 법 표시 (홈 > 설정에서 끄기 가능)
- **발음 듣기**: 일본어 옆 🔊 버튼을 누르면 iOS 내장 일본어 음성으로 읽어줌 (인터넷 불필요, 무음 모드에서도 재생). "발음 자동 재생"을 켜면 카드가 넘어갈 때와 정답을 확인할 때 자동으로 읽어줌
- **단어 암기**: 카드를 탭해서 뒤집기 → "몰라요 / 외웠어요", 모르는 단어만 보기
- **단어 퀴즈**: 5지선다 10문제 (일본어→뜻, 뜻→일본어 섞어서)
- **회화 표현 퀴즈**: "○○○라고 할 때 뭐라고 할까?" + 일본어 보기 5개 → 정답 확인 → 해설. **아직 안 푼 문제부터** 나와요 (레벨당 20문제 수록)
- **회화 문제 자동 업데이트**: 앱을 열 때 인터넷에서 새 문제를 받아와 합쳐요 (아래 설정 필요)
- **오답노트**, **진도**(외운 단어, 정답률, 푼 회화 문제 수)

## Xcode에서 실행하기 (Mac 필요, iOS 17+)
1. Xcode → **File > New > Project… > iOS > App**
   - Product Name: `NihongoApp` / Interface: **SwiftUI** / Language: **Swift**
2. 자동 생성된 `ContentView.swift`, `NihongoAppApp.swift` 파일은 **삭제**하기 (Move to Trash)
3. 이 폴더의 `NihongoApp/` 안에 있는 파일 전부(.swift 10개 + .json 2개)를 Xcode 왼쪽 프로젝트 목록으로 끌어다 놓기
   - **"Copy items if needed"** 체크, **Add to targets: NihongoApp** 체크 (JSON 파일이 앱에 포함돼야 함)
4. 타겟 설정 → General → Minimum Deployments를 **iOS 17.0** 이상으로
5. 시뮬레이터 선택 후 ▶ 실행
   - 내 아이폰에서 실행하려면: 아이폰 연결 → Signing & Capabilities에서 Team에 본인 Apple ID 선택 → 아이폰 선택 후 ▶
   - 발음이 안 나오면: 아이폰 설정 > 손쉬운 사용 > 음성 콘텐츠 > 음성 > 일본어에서 음성을 내려받기

## 자동 업데이트
이미 `mingichoo/nihongo-app` 저장소의 `data/phrases.json`, `data/words.json`에 연결돼 있어요.
- 앱을 열 때(6시간에 한 번) 확인하고, 홈 화면을 아래로 당기면 바로 확인해요
- 매주 자동으로 새 문제가 추가돼요. 앱을 다시 설치할 필요 없어요
- 같은 `id`는 내용이 바뀌고, 새 `id`는 추가돼요

## 문제 추가하는 법
일본어는 `[漢字|かな]` 형식으로 쓰면 한자 위에 후리가나가 붙어요.

**phrases.json**
```json
{
  "version": 3,
  "phrases": [
    { "id": "n5-p021", "level": "N5",
      "situation": "\"영수증 주세요\"",
      "options": ["レシートをください", "レシートをあげます", "レシートがほしいですか", "レシートをもらいました", "レシートはいりません"],
      "answer": "レシートをください",
      "explanation": "～をください = ~을 주세요." }
  ]
}
```
- `options`는 5개, `answer`는 options 중 하나와 **글자까지 똑같아야** 해요 (보기 순서는 앱이 섞어줌)
- `id`는 겹치지 않게

**words.json** (단어는 `[高い|たかい]`처럼 단어 전체에 읽기를 붙이면 단어 위에 통째로 표시돼요)
```json
{ "id": "n5-w016", "level": "N5", "kanji": "本", "kana": "ほん", "furigana": "[本|ほん]", "meaning": "책",
  "pos": "명사", "examples": [{ "ja": "[本|ほん]を[読|よ]みます。", "ko": "책을 읽습니다." }] }
```

## 파일 구성
| 파일 | 역할 |
|---|---|
| NihongoApp.swift | 앱 시작점 |
| Models.swift | 데이터 구조, 후리가나 표기 처리 |
| DataStore.swift | JSON 로딩, 원격 업데이트, 퀴즈 생성, 학습 기록 저장 |
| FuriganaText.swift | 한자 위에 후리가나를 올리는 화면 요소 |
| Speaker.swift | 일본어 발음 읽기 (🔊 버튼) |
| ContentView.swift | 홈 (레벨 선택, 메뉴, 진도, 설정) |
| FlashcardView.swift | 단어 암기 카드 |
| QuizView.swift | 5지선다 퀴즈 / 해설 / 결과 |
| words.json | 회화에서 자주 쓰는 단어 216개 (여행·이자카야·친구·연인 단어 포함) |
| phrases.json | 회화 표현 문제 106개 (기본 60 + 여행·이자카야·친구·연인 46) |
