# にほんご — JLPT N5~N3 일본어 학습

- **웹앱**: https://mingichoo.github.io/testpage/ (아이폰 Safari → 공유 → 홈 화면에 추가)
- **문제 데이터**: `data/phrases.json`(회화), `data/words.json`(단어) — 이 파일이 바뀌면 웹앱과 iOS 앱에 자동 반영
- **iOS 앱 소스**: `ios/` (Xcode용 SwiftUI). 빌드할 때 `data/`의 JSON 두 개를 함께 넣으세요

## 데이터 형식
- 일본어는 `[漢字|かな]`로 쓰면 한자 위에 후리가나가 붙어요
- `phrases.json`의 `version`을 올리면 iOS 앱이 새 문제를 받아가요
- 회화 문제: `situation`, `options`(5개), `answer`, `explanation`, `translations`(보기별 해석), `vocab`(단어·품사·뜻)
- 단어: `kanji`, `kana`, `furigana`, `meaning`, `pos`

매주 한 번 실제 회화 표현을 조사해서 새 문제가 자동으로 추가돼요.
