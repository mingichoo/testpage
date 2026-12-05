import SwiftUI

/// 5지선다 퀴즈 화면 (단어 / 회화 / 오답노트 공통)
/// 위: 닫기 + 진행 표시 / 문제 카드(읽기·한자를 줄로 나눠 크게) / 큰 보기 버튼
/// 정답 확인 후: 아래에서 결과 시트(정답이에요! / 틀렸어요!) + 보기 아래 자세한 해설
struct QuizView: View {
    @EnvironmentObject private var store: DataStore
    @Environment(\.dismiss) private var dismiss
    let title: String
    let makeItems: () -> [QuizItem]

    @AppStorage("autoSpeak") private var autoSpeak = false
    @AppStorage("showFurigana") private var showFurigana = true
    @State private var items: [QuizItem] = []
    @State private var index = 0
    @State private var selected: String?
    @State private var checked = false
    @State private var correctCount = 0
    @State private var started = false
    @State private var showDetail = false

    private let blue = Color(red: 0.36, green: 0.53, blue: 0.94)
    private let green = Color(red: 0.35, green: 0.82, blue: 0.49)
    private let coral = Color(red: 0.94, green: 0.54, blue: 0.44)

    var body: some View {
        VStack(spacing: 0) {
            header
            if started && items.isEmpty {
                Spacer(); ContentUnavailableMessage(text: "풀 문제가 없어요"); Spacer()
            } else if started && index >= items.count {
                resultView
            } else if let item = items[safe: index] {
                questionView(item)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { if !started { start() } }
    }

    // MARK: - 상단

    private var header: some View {
        VStack(spacing: 0) {
            ZStack {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.title3.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 44, height: 44)
                    }
                    Spacer()
                }
                if !items.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.seal.fill")
                        Text("\(min(index + 1, items.count))").bold()
                        Text("/ \(items.count)").opacity(0.85)
                    }
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .background(LinearGradient(colors: [blue.opacity(0.85), blue], startPoint: .topLeading, endPoint: .bottomTrailing), in: Capsule())
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 50)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle().fill(Color(.separator))
                    Rectangle().fill(blue)
                        .frame(width: items.isEmpty ? 0 : geo.size.width * CGFloat(index + (checked ? 1 : 0)) / CGFloat(items.count))
                }
            }
            .frame(height: 3)
        }
    }

    // MARK: - 문제

    private func questionView(_ item: QuizItem) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 8) {
                    questionCard(item)
                        .padding(.top, 12)
                        .padding(.bottom, 2)
                    ForEach(item.options, id: \.self) { option in
                        optionRow(option, item: item)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }
            .scrollBounceBehavior(.basedOnSize)   // 화면에 다 들어가면 스크롤 안 됨
            bottomPanel(item)
        }
        .sheet(isPresented: $showDetail) {
            NavigationStack {
                ScrollView { detailBox(item).padding(16) }
                    .navigationTitle("해설")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("닫기") { showDetail = false } } }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private func questionCard(_ item: QuizItem) -> some View {
        let speech = item.speech[item.prompt]
        let instruction = item.kind == .phrase ? "일본어로 뭐라고 할까요?" : (speech != nil ? "단어의 뜻을 고르세요!" : "일본어로 알맞은 것은?")
        return VStack(spacing: 0) {
            Text(instruction).font(.subheadline).foregroundStyle(.secondary)
            if let speech {
                // 읽기 줄과 한자 줄을 따로: 서로 겹치지 않고 한눈에 보임
                // 읽기는 히라가나로. 단어가 전부 히라가나면 읽기 줄은 비워 둠
                let yomi = Furigana.toHiragana(speech)
                Text(showFurigana && yomi != Furigana.plain(item.prompt) ? yomi : " ")
                    .font(.system(size: 23, weight: .regular, design: .serif))
                    .padding(.top, 8)
                Text(Furigana.plain(item.prompt))
                    .font(.system(size: 48, weight: .heavy, design: .serif))
                    .minimumScaleFactor(0.5).lineLimit(1)
                Line().stroke(style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    .foregroundStyle(.secondary.opacity(0.6))
                    .frame(width: 160, height: 2)
                    .padding(.top, 6)
            } else {
                Text(item.prompt)
                    .font(.system(size: 19, weight: .heavy))
                    .multilineTextAlignment(.center)
                    .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 14)
        .overlay(alignment: .topLeading) {
            if let pos = item.promptPOS { PosBadge(pos: pos).padding(14) }
        }
        .overlay(alignment: .topTrailing) {
            if let speech { SpeakButton(text: speech).padding(6) }
            else if let lv = store.level(of: item) {
                Text([item.category, lv.rawValue].compactMap { $0 }.joined(separator: " · ")).font(.caption.weight(.bold)).foregroundStyle(.secondary).padding(16)
            }
        }
        .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color(.separator), lineWidth: 2))
    }

    private func optionRow(_ text: String, item: QuizItem) -> some View {
        let isSelected = selected == text
        let isAnswer = text == item.answer
        let speech = item.speech[text]
        var border = Color(.separator)
        var fill = Color(.systemBackground)
        var icon: (String, Color)? = nil
        if checked {
            if isAnswer { border = green.opacity(0.8); fill = green.opacity(0.12); icon = ("checkmark", green) }
            else if isSelected { border = coral.opacity(0.8); fill = coral.opacity(0.12); icon = ("xmark", coral) }
        } else if isSelected {
            border = blue; fill = blue.opacity(0.08)
        }

        return HStack(spacing: 6) {
            Button {
                // 일본어 보기는 누르면 바로 읽어줌 (정답 확인 후에도 다시 들을 수 있음)
                if let speech { Speaker.shared.speak(speech) }
                guard !checked else { return }
                selected = text
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    if speech != nil {
                        FuriganaText(text, font: .system(size: 16.5, weight: .bold), rubyFont: .footnote.weight(.semibold), rubyGap: 1, lineSpacing: 3)
                    } else {
                        Text(text).font(.system(size: 18, weight: .bold)).multilineTextAlignment(.leading)
                    }
                    if checked, let note = item.optionNotes[text] {
                        FuriganaInlineText(note, font: .footnote).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 38, alignment: .leading)
                .padding(.leading, 18).padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if let speech { SpeakButton(text: speech, size: .callout).frame(width: 34) }
            if let icon {
                Image(systemName: icon.0)
                    .font(.system(size: 14, weight: .black))
                    .foregroundStyle(.black.opacity(0.75))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(icon.1))
            }
        }
        .padding(.trailing, icon == nil && speech == nil ? 16 : 14)
        .frame(minHeight: 54)
        .background(fill, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(border, lineWidth: 2))
    }

    /// 자세한 해설: 정답 / 해설 / 단어 정리 / 예문
    private func detailBox(_ item: QuizItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let s = item.speech[item.answer] {
                Text("정답").font(.subheadline.weight(.bold))
                HStack(alignment: .bottom) {
                    FuriganaText(item.answer, font: .body.weight(.bold), rubyFont: .caption, rubyGap: 2)
                    SpeakButton(text: s, size: .body)
                }
            }
            if item.kind == .phrase, let ex = item.explanation {
                FuriganaInlineText(ex, font: .callout)
            }
            if !item.vocab.isEmpty {
                Text("단어 정리").font(.subheadline.weight(.bold)).padding(.top, 4)
                ForEach(item.vocab, id: \.self) { v in
                    HStack(spacing: 8) {
                        PosBadge(pos: v.pos)
                        FuriganaInlineText(v.word, font: .body.weight(.semibold))
                        Text(v.meaning).font(.callout).foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                    }
                }
            }
            if !item.examples.isEmpty {
                Text("예문").font(.subheadline.weight(.bold)).padding(.top, 4)
                VStack(spacing: 8) {
                    ForEach(Array(item.examples.enumerated()), id: \.offset) { i, ex in
                        ExampleRow(index: i + 1, example: ex)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
        .padding(.top, 4)
    }

    // MARK: - 아래 결과 시트

    private func bottomPanel(_ item: QuizItem) -> some View {
        let good = selected == item.answer
        let tint = good ? green : coral
        return VStack(alignment: .leading, spacing: 0) {
            if checked {
                HStack(spacing: 10) {
                    Image(systemName: good ? "checkmark" : "xmark")
                        .font(.system(size: 15, weight: .black))
                        .foregroundStyle(.black.opacity(0.75))
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(tint))
                    Text(good ? "정답이에요!" : "틀렸어요!").font(.title3.weight(.heavy)).foregroundStyle(tint)
                    Spacer()
                    Button("해설 보기") { showDetail = true }
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Color.primary.opacity(0.08), in: Capsule())
                }
                Text(feedbackText(item)).font(.subheadline).foregroundStyle(tint)
                    .padding(.top, 6).padding(.bottom, 12)
            }
            Button {
                if checked {
                    showDetail = false
                    selected = nil
                    checked = false
                    withAnimation { index += 1 }
                    speakPrompt()
                } else {
                    check(item)
                }
            } label: {
                Text(checked ? (index + 1 < items.count ? "다음" : "결과 보기") : "정답 확인")
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(checked ? tint : blue, in: Capsule())
            }
            .buttonStyle(.plain)
            .opacity(selected == nil ? 0.4 : 1)
            .disabled(selected == nil)
        }
        .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 10)
        .background(checked ? tint.opacity(0.1) : Color.clear)
        .overlay(alignment: .top) { Divider() }
    }

    private func feedbackText(_ item: QuizItem) -> String {
        switch item.kind {
        case .word:
            if item.speech[item.answer] != nil {
                let meaning = item.optionNotes[item.answer]?.components(separatedBy: " · ").first ?? ""
                return "\(Furigana.plain(item.answer))는 '\(meaning)'을 뜻해요."
            }
            return "\(Furigana.plain(item.prompt))는 '\(item.answer)'을 뜻해요."
        case .phrase:
            if let tr = item.optionNotes[item.answer] { return "'\(tr)'라는 뜻이에요." }
            return ""
        }
    }

    private func check(_ item: QuizItem) {
        let correct = selected == item.answer
        if correct { correctCount += 1 }
        store.record(item, correct: correct, level: store.level(of: item))
        UINotificationFeedbackGenerator().notificationOccurred(correct ? .success : .error)
        withAnimation { checked = true }
        if autoSpeak, let s = item.speech[item.answer] { Speaker.shared.speak(s) }
    }

    // MARK: - 결과

    private var resultView: some View {
        VStack(spacing: 16) {
            Spacer()
            Text(correctCount == items.count ? "🎉" : "📝").font(.system(size: 64))
            Text("\(items.count)문제 중 \(correctCount)개 정답").font(.title.weight(.bold))
            Text("정답률 \(Int(Double(correctCount) / Double(max(items.count, 1)) * 100))%")
                .foregroundStyle(.secondary)
            if items.count - correctCount > 0 {
                Text("틀린 문제는 오답노트에 저장됐어요").font(.callout).foregroundStyle(.secondary)
            }
            Button("다시 풀기") { start() }
                .buttonStyle(.borderedProminent)
                .padding(.top)
            Button("홈으로") { dismiss() }
            Spacer()
        }
        .padding()
    }

    private func start() {
        items = makeItems()
        index = 0
        selected = nil
        checked = false
        correctCount = 0
        started = true
        speakPrompt()
    }

    /// 단어 문제가 처음 나오면 단어를 한 번 읽어줌
    private func speakPrompt() {
        guard let item = items[safe: index], let s = item.speech[item.prompt] else { return }
        Speaker.shared.speak(s)
    }
}

/// 점선용 가로선
private struct Line: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.width, y: rect.midY))
        return p
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
