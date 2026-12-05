import Foundation

/// JLPT 레벨
enum JLPTLevel: String, Codable, CaseIterable, Identifiable {
    case n5 = "N5"
    case n4 = "N4"
    case n3 = "N3"
    /// N5~N3 통합 (화면 선택용, 데이터에는 쓰지 않음)
    case all = "전체"

    var id: String { rawValue }
    /// 실제 시험 레벨만
    static var testLevels: [JLPTLevel] { [.n5, .n4, .n3] }
}

/// 단어 (words.json)
struct Word: Codable, Identifiable, Hashable {
    let id: String
    let level: JLPTLevel
    let kanji: String        // 표기 (한자 또는 가나)
    let kana: String         // 읽기
    let furigana: String?    // 후리가나 표기  예: "[食べる|たべる]" (단어 전체 위에 읽기)
    let meaning: String      // 한국어 뜻
    let pos: String?         // 품사 (명사, 동사, い형용사, な형용사, 부사 …)
    let examples: [Example]? // 회화 예문 (후리가나 표기 가능)

    /// 화면 표시용 (후리가나가 없으면 한자 위에 읽기 전체를 올림)
    var display: String {
        if let furigana { return furigana }
        return kanji == kana ? kanji : "[\(kanji)|\(kana)]"
    }
}

/// 회화 표현 문제
/// "○○○라고 할 때 뭐라고 하나요?" 형식. 일본어 문장은 [漢字|かな] 후리가나 표기
struct PhraseQuestion: Codable, Identifiable, Hashable {
    let id: String
    let level: JLPTLevel
    let category: String?    // 분류: 여행 / 이자카야 / 친구 / 연인 (없으면 기본)
    let situation: String    // 한국어 상황/표현
    let options: [String]    // 보기 5개 (정답 포함)
    let answer: String       // 정답 (options 중 하나와 정확히 일치해야 함)
    let explanation: String  // 해설
    let translations: [String: String]?  // 보기별 한국어 해석 (키 = 보기 문자열)
    let vocab: [Vocab]?                  // 핵심 단어
}

/// 예문
struct Example: Codable, Hashable {
    let ja: String   // 일본어 ([漢字|かな] 표기)
    let ko: String   // 한국어 해석
}

/// 해설에 나오는 단어 (품사 포함)
struct Vocab: Codable, Hashable {
    let word: String     // 후리가나 표기 가능
    let pos: String      // 명사, 동사, 조사, 문형 …
    let meaning: String
}

/// phrases.json 형식 (원격 업데이트도 같은 형식)
struct PhrasePack: Codable {
    let version: Int
    let phrases: [PhraseQuestion]
}

/// 퀴즈 화면에서 쓰는 공통 문제 형식
struct QuizItem: Identifiable, Hashable {
    enum Kind: Hashable { case word, phrase }

    let id: String           // 오답노트 저장용 키 ("w-..." / "p-...")
    let kind: Kind
    let prompt: String       // 질문 (후리가나 표기 가능)
    let subPrompt: String?
    let options: [String]    // 섞인 보기 5개
    let answer: String
    let explanation: String?
    let promptPOS: String?                // 질문 단어의 품사
    let optionNotes: [String: String]     // 정답 확인 후 보기 아래에 보여줄 해석
    let vocab: [Vocab]                    // 해설의 단어 정리
    var examples: [Example] = []          // 단어 퀴즈: 정답 단어가 들어간 예문
    /// 발음 듣기용 텍스트. 키 = 질문 또는 보기 문자열, 값 = 읽어줄 일본어. 한국어 항목은 없음
    let speech: [String: String]
    var category: String? = nil           // 회화 문제 분류 (여행·이자카야·친구·연인)
}

/// 후리가나 표기 처리: "[駅|えき]はどこですか"
enum Furigana {
    struct Piece: Hashable {
        let base: String
        let ruby: String?
    }

    private static let regex = try! NSRegularExpression(pattern: #"\[([^|\]]+)\|([^\]]+)\]"#)

    /// 한자만 남김: "駅はどこですか"
    static func plain(_ s: String) -> String {
        replace(s, template: "$1")
    }

    /// 읽기만 남김: "えきはどこですか"
    static func reading(_ s: String) -> String {
        replace(s, template: "$2")
    }

    private static func replace(_ s: String, template: String) -> String {
        let range = NSRange(s.startIndex..., in: s)
        return regex.stringByReplacingMatches(in: s, range: range, withTemplate: template)
    }

    /// 카타카나 → 히라가나 (ー는 그대로)
    static func toHiragana(_ s: String) -> String {
        s.applyingTransform(.hiraganaToKatakana, reverse: true) ?? s
    }

    /// 화면 배치용 조각. 후리가나가 붙은 한자는 한 덩어리,
    /// 카타카나 덩어리는 히라가나 읽기를 자동으로 붙인 한 덩어리,
    /// 나머지 일본어는 글자 단위(줄바꿈 가능), 한국어·영어는 단어 단위
    static func pieces(_ s: String) -> [Piece] {
        var out: [Piece] = []
        let ns = s as NSString
        var cursor = 0

        func addPlain(_ text: String) {
            var buf = ""
            var kata = ""
            func flushKata() {
                guard !kata.isEmpty else { return }
                // ー만 있는 경우는 읽기 없이
                if kata.allSatisfy({ $0 == "ー" }) { out.append(Piece(base: kata, ruby: nil)) }
                else { out.append(Piece(base: kata, ruby: toHiragana(kata))) }
                kata = ""
            }
            for ch in text {
                if isKatakana(ch) {
                    if !buf.isEmpty { out.append(Piece(base: buf, ruby: nil)); buf = "" }
                    kata.append(ch)
                    continue
                }
                flushKata()
                if isJapanese(ch) {
                    if !buf.isEmpty { out.append(Piece(base: buf, ruby: nil)); buf = "" }
                    out.append(Piece(base: String(ch), ruby: nil))
                } else {
                    buf.append(ch)
                    if ch == " " { out.append(Piece(base: buf, ruby: nil)); buf = "" }
                }
            }
            flushKata()
            if !buf.isEmpty { out.append(Piece(base: buf, ruby: nil)) }
        }

        for m in regex.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            if m.range.location > cursor {
                addPlain(ns.substring(with: NSRange(location: cursor, length: m.range.location - cursor)))
            }
            out.append(Piece(base: ns.substring(with: m.range(at: 1)), ruby: ns.substring(with: m.range(at: 2))))
            cursor = m.range.location + m.range.length
        }
        if cursor < ns.length { addPlain(ns.substring(from: cursor)) }
        return out
    }

    /// カタカナ(ァ〜ヺ)와 장음 ー
    private static func isKatakana(_ ch: Character) -> Bool {
        guard let v = ch.unicodeScalars.first?.value else { return false }
        return (0x30A1...0x30FA).contains(v) || v == 0x30FC
    }

    private static func isJapanese(_ ch: Character) -> Bool {
        guard let v = ch.unicodeScalars.first?.value else { return false }
        return (0x3000...0x30FF).contains(v) || (0x4E00...0x9FFF).contains(v) || (0xFF00...0xFFEF).contains(v)
    }
}
