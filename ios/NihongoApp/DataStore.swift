import Foundation
import SwiftUI

/// 데이터 로딩 + 원격 업데이트 + 학습 기록 저장 (UserDefaults)
@MainActor
final class DataStore: ObservableObject {
    // MARK: - 원격 업데이트 설정
    /// 회화 문제 업데이트 주소. phrases.json과 같은 형식({"version": N, "phrases": [...]})의 파일 주소를 넣으세요.
    /// 예) GitHub 저장소에 올린 파일의 raw 주소:
    /// URL(string: "https://raw.githubusercontent.com/내아이디/nihongo-data/main/phrases.json")
    /// nil이면 업데이트 확인을 하지 않고 앱에 들어 있는 문제만 사용해요.
    static let remoteBase = "https://raw.githubusercontent.com/mingichoo/testpage/main/data/"
    static let remotePhrasesURL: URL? = URL(string: remoteBase + "phrases.json")
    /// 단어 업데이트 주소 (words.json과 같은 형식의 배열)
    static let remoteWordsURL: URL? = URL(string: remoteBase + "words.json")

    @Published private(set) var words: [Word] = []
    @Published private(set) var phrases: [PhraseQuestion] = []
    @Published private(set) var phrasesVersion = 0
    @Published private(set) var loadError: String?
    @Published private(set) var updateMessage: String?
    @Published private(set) var isUpdating = false

    /// 외운 단어 id
    @Published private(set) var knownWords: Set<String> = []
    /// 틀린 문제 id (오답노트)
    @Published private(set) var wrongItems: Set<String> = []
    /// 한 번이라도 푼 회화 문제 id (안 푼 문제부터 출제)
    @Published private(set) var seenPhrases: Set<String> = []
    /// 레벨별 정답/시도 수  예: "N5.correct", "N5.total"
    @Published private(set) var stats: [String: Int] = [:]

    static let optionCount = 5

    private let defaults = UserDefaults.standard
    private enum Key {
        static let known = "knownWords"
        static let wrong = "wrongItems"
        static let seen = "seenPhrases"
        static let stats = "stats"
        static let lastCheck = "lastUpdateCheck"
    }

    /// 다운로드한 문제를 저장해두는 위치
    private var cacheURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("phrases_remote.json")
    }
    private var wordsCacheURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("words_remote.json")
    }

    init() {
        loadData()
        knownWords = Set(defaults.stringArray(forKey: Key.known) ?? [])
        wrongItems = Set(defaults.stringArray(forKey: Key.wrong) ?? [])
        seenPhrases = Set(defaults.stringArray(forKey: Key.seen) ?? [])
        stats = (defaults.dictionary(forKey: Key.stats) as? [String: Int]) ?? [:]
    }

    // MARK: - 로딩

    private func loadData() {
        do {
            words = try decodeBundle("words")
            let bundled: PhrasePack = try decodeBundle("phrases")
            apply(bundled)
            // 이전에 다운로드한 업데이트가 있으면 합치기
            if let data = try? Data(contentsOf: cacheURL),
               let cached = try? JSONDecoder().decode(PhrasePack.self, from: data),
               cached.version > bundled.version {
                apply(cached)
            }
            if let data = try? Data(contentsOf: wordsCacheURL),
               let cachedWords = try? JSONDecoder().decode([Word].self, from: data) {
                mergeWords(cachedWords)
            }
        } catch {
            loadError = "데이터를 불러오지 못했어요: \(error.localizedDescription)"
        }
    }

    private func decodeBundle<T: Decodable>(_ name: String) throws -> T {
        guard let url = Bundle.main.url(forResource: name, withExtension: "json") else {
            throw NSError(domain: "DataStore", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "\(name).json 파일이 앱에 포함되지 않았어요 (Target Membership 확인)"])
        }
        return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
    }

    /// 같은 id는 새 내용으로 바꾸고, 새 id는 추가
    @discardableResult
    private func apply(_ pack: PhrasePack) -> Int {
        let valid = pack.phrases.filter { p in
            let ok = p.options.contains(p.answer) && p.options.count >= 2
            if !ok { print("⚠️ \(p.id): 정답이 보기 안에 없어서 건너뜀") }
            return ok
        }
        var byID = Dictionary(phrases.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let before = byID.count
        for p in valid { byID[p.id] = p }
        phrases = byID.values.sorted { $0.id < $1.id }
        phrasesVersion = max(phrasesVersion, pack.version)
        return byID.count - before
    }

    /// 같은 id는 새 내용으로, 새 id는 추가. 추가된 개수 반환
    @discardableResult
    private func mergeWords(_ incoming: [Word]) -> Int {
        var byID = Dictionary(words.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let before = byID.count
        for w in incoming { byID[w.id] = w }
        words = byID.values.sorted { $0.id < $1.id }
        return byID.count - before
    }

    // MARK: - 원격 업데이트

    /// 앱 실행 시 자동 호출 (6시간에 한 번). force = 당겨서 새로고침
    func checkForUpdates(force: Bool = false) async {
        guard let url = Self.remotePhrasesURL, !isUpdating else { return }
        let last = defaults.double(forKey: Key.lastCheck)
        if !force, Date().timeIntervalSince1970 - last < 6 * 3600 { return }

        isUpdating = true
        defer { isUpdating = false }
        do {
            var request = URLRequest(url: url)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                updateMessage = "업데이트 서버에 연결하지 못했어요"
                return
            }
            let pack = try JSONDecoder().decode(PhrasePack.self, from: data)
            defaults.set(Date().timeIntervalSince1970, forKey: Key.lastCheck)
            guard pack.version > phrasesVersion else {
                if force { updateMessage = "이미 최신 문제예요" }
                return
            }
            try data.write(to: cacheURL, options: .atomic)
            let added = apply(pack)
            let addedWords = await updateWords()
            var parts: [String] = []
            if added > 0 { parts.append("회화 문제 \(added)개") }
            if addedWords > 0 { parts.append("단어 \(addedWords)개") }
            updateMessage = parts.isEmpty ? "문제가 업데이트됐어요" : "새 " + parts.joined(separator: ", ") + "가 추가됐어요"
        } catch {
            updateMessage = "업데이트 실패: \(error.localizedDescription)"
        }
    }

    /// 단어 파일 받아서 합치기 (회화 문제 버전이 올라갈 때 같이)
    private func updateWords() async -> Int {
        guard let url = Self.remoteWordsURL else { return 0 }
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let incoming = try? JSONDecoder().decode([Word].self, from: data) else { return 0 }
        try? data.write(to: wordsCacheURL, options: .atomic)
        return mergeWords(incoming)
    }

    func clearUpdateMessage() { updateMessage = nil }

    // MARK: - 조회

    func words(for level: JLPTLevel) -> [Word] {
        level == .all ? words : words.filter { $0.level == level }
    }

    func phrases(for level: JLPTLevel) -> [PhraseQuestion] {
        level == .all ? phrases : phrases.filter { $0.level == level }
    }

    /// 오늘의 회화 표현: 날짜마다 하나씩, 매일 바뀜 (같은 날에는 같은 표현)
    func todayPhrase(date: Date = Date()) -> PhraseQuestion? {
        guard !phrases.isEmpty else { return nil }
        let day = Calendar.current.ordinality(of: .day, in: .era, for: date) ?? 0
        let sorted = phrases.sorted { $0.id < $1.id }
        // 레벨이 골고루 섞이도록 건너뛰며 선택
        return sorted[(day * 37) % sorted.count]
    }

    func knownCount(for level: JLPTLevel) -> Int {
        words(for: level).filter { knownWords.contains($0.id) }.count
    }

    func unseenCount(for level: JLPTLevel) -> Int {
        phrases(for: level).filter { !seenPhrases.contains($0.id) }.count
    }

    func accuracy(for level: JLPTLevel) -> Double? {
        let levels = level == .all ? JLPTLevel.testLevels : [level]
        let total = levels.reduce(0) { $0 + (stats["\($1.rawValue).total"] ?? 0) }
        let correct = levels.reduce(0) { $0 + (stats["\($1.rawValue).correct"] ?? 0) }
        guard total > 0 else { return nil }
        return Double(correct) / Double(total)
    }

    // MARK: - 기록

    func setKnown(_ word: Word, _ isKnown: Bool) {
        if isKnown { knownWords.insert(word.id) } else { knownWords.remove(word.id) }
        defaults.set(Array(knownWords), forKey: Key.known)
    }

    func record(_ item: QuizItem, correct: Bool, level: JLPTLevel?) {
        if correct { wrongItems.remove(item.id) } else { wrongItems.insert(item.id) }
        defaults.set(Array(wrongItems), forKey: Key.wrong)

        if item.kind == .phrase {
            seenPhrases.insert(String(item.id.dropFirst(2)))
            defaults.set(Array(seenPhrases), forKey: Key.seen)
        }

        if let level {
            stats["\(level.rawValue).total", default: 0] += 1
            if correct { stats["\(level.rawValue).correct", default: 0] += 1 }
            defaults.set(stats, forKey: Key.stats)
        }
    }

    func resetProgress() {
        knownWords = []; wrongItems = []; seenPhrases = []; stats = [:]
        for key in [Key.known, Key.wrong, Key.seen, Key.stats] { defaults.removeObject(forKey: key) }
    }

    // MARK: - 퀴즈 생성

    /// 단어 퀴즈: 일본어 → 뜻, 뜻 → 일본어를 섞어서 출제
    func wordQuiz(level: JLPTLevel, count: Int = 10) -> [QuizItem] {
        words(for: level).shuffled().prefix(count).enumerated().map { index, word in
            makeWordItem(word, reverse: index % 2 == 1)
        }
    }

    /// 회화 표현 퀴즈: 아직 안 푼 문제를 먼저, 그다음 나머지에서 랜덤
    func phraseQuiz(level: JLPTLevel, count: Int = 10) -> [QuizItem] {
        let all = phrases(for: level)
        let unseen = all.filter { !seenPhrases.contains($0.id) }.shuffled()
        let seen = all.filter { seenPhrases.contains($0.id) }.shuffled()
        return (unseen + seen).prefix(count).map(makePhraseItem)
    }

    /// 오답노트 다시 풀기
    func wrongQuiz() -> [QuizItem] {
        var items: [QuizItem] = []
        for id in wrongItems {
            if id.hasPrefix("w-"), let w = words.first(where: { "w-\($0.id)" == id }) {
                items.append(makeWordItem(w, reverse: Bool.random()))
            } else if id.hasPrefix("p-"), let p = phrases.first(where: { "p-\($0.id)" == id }) {
                items.append(makePhraseItem(p))
            }
        }
        return items.shuffled()
    }

    func level(of item: QuizItem) -> JLPTLevel? {
        let raw = String(item.id.dropFirst(2))
        switch item.kind {
        case .word: return words.first { $0.id == raw }?.level
        case .phrase: return phrases.first { $0.id == raw }?.level
        }
    }

    private func makeWordItem(_ word: Word, reverse: Bool) -> QuizItem {
        // 오답 보기: 같은 레벨에서 우선, 부족하면 전체에서
        var pool = words(for: word.level).filter { $0.id != word.id && $0.meaning != word.meaning }
        if pool.count < Self.optionCount - 1 {
            pool = words.filter { $0.id != word.id && $0.meaning != word.meaning }
        }
        let distractors = Array(pool.shuffled().prefix(Self.optionCount - 1))
        let choices = [word] + distractors
        let explanation = "\(word.display) = \(word.meaning)"
        let vocab = [Vocab(word: word.display, pos: word.pos ?? "단어", meaning: word.meaning)]

        if reverse {
            // 뜻 → 일본어 (보기마다 발음 듣기 가능, 확인 후 각 보기의 뜻 표시)
            var speech: [String: String] = [:]
            var notes: [String: String] = [:]
            for w in choices {
                speech[w.display] = w.kana
                notes[w.display] = "\(w.meaning) · \(w.pos ?? "")"
            }
            return QuizItem(id: "w-\(word.id)", kind: .word,
                            prompt: word.meaning,
                            subPrompt: "일본어로 알맞은 것은?",
                            options: choices.map(\.display).shuffled(), answer: word.display,
                            explanation: explanation, promptPOS: nil,
                            optionNotes: notes, vocab: vocab, examples: word.examples ?? [], speech: speech)
        } else {
            // 일본어 → 뜻 (확인 후 각 뜻이 어떤 단어인지 표시)
            var notes: [String: String] = [:]
            for w in choices { notes[w.meaning] = "\(w.display) · \(w.pos ?? "")" }
            return QuizItem(id: "w-\(word.id)", kind: .word,
                            prompt: word.display,
                            subPrompt: "뜻은?",
                            options: choices.map(\.meaning).shuffled(),
                            answer: word.meaning,
                            explanation: explanation, promptPOS: word.pos,
                            optionNotes: notes, vocab: vocab, examples: word.examples ?? [],
                            speech: [word.display: word.kana])
        }
    }

    private func makePhraseItem(_ p: PhraseQuestion) -> QuizItem {
        // 문장은 한자 그대로 읽히는 게 더 자연스러움 (조사 は를 'wa'로 읽는 등)
        var speech: [String: String] = [:]
        for o in p.options { speech[o] = Furigana.plain(o) }
        return QuizItem(id: "p-\(p.id)", kind: .phrase,
                        prompt: p.situation,
                        subPrompt: "일본어로 뭐라고 할까요?",
                        options: p.options.shuffled(), answer: p.answer,
                        explanation: p.explanation, promptPOS: nil,
                        optionNotes: p.translations ?? [:], vocab: p.vocab ?? [], speech: speech,
                        category: p.category)
    }
}
