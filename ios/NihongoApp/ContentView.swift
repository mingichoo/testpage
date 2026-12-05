import SwiftUI

/// 홈 화면: 레벨 선택 + 학습 메뉴
struct ContentView: View {
    @EnvironmentObject private var store: DataStore
    @AppStorage("selectedLevel") private var levelRaw = JLPTLevel.n5.rawValue
    @State private var showSettings = false

    private var level: JLPTLevel { JLPTLevel(rawValue: levelRaw) ?? .n5 }

    var body: some View {
        NavigationStack {
            List {
                if let error = store.loadError {
                    Section { Text(error).foregroundStyle(.red) }
                }

                Section {
                    Picker("레벨", selection: $levelRaw) {
                        ForEach(JLPTLevel.allCases) { Text($0.rawValue).tag($0.rawValue) }
                    }
                    // 전체 = N5~N3 통합 학습
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())

                    if let today = store.todayPhrase() {
                        TodayPhraseCard(phrase: today)
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }
                }

                Section("단어") {
                    NavigationLink {
                        FlashcardView(level: level)
                    } label: {
                        MenuRow(icon: "rectangle.on.rectangle.angled", color: .orange,
                                title: "단어 암기", detail: "카드를 넘기며 외우기")
                    }
                    NavigationLink {
                        QuizView(title: "\(level == .all ? "통합" : level.rawValue) 단어 퀴즈") {
                            store.wordQuiz(level: level)
                        }
                    } label: {
                        MenuRow(icon: "character.book.closed", color: .blue,
                                title: "단어 퀴즈", detail: "5지선다 · 10문제")
                    }
                }

                Section("회화 표현") {
                    NavigationLink {
                        QuizView(title: "\(level == .all ? "통합" : level.rawValue) 회화 표현") {
                            store.phraseQuiz(level: level)
                        }
                    } label: {
                        MenuRow(icon: "bubble.left.and.bubble.right", color: .green,
                                title: "이럴 땐 뭐라고 할까?",
                                detail: "안 푼 문제 \(store.unseenCount(for: level))개 · 전체 \(store.phrases(for: level).count)개")
                    }
                }

                Section("복습") {
                    NavigationLink {
                        QuizView(title: "오답노트") { store.wrongQuiz() }
                    } label: {
                        MenuRow(icon: "exclamationmark.bubble", color: .red,
                                title: "오답노트", detail: "틀린 문제 \(store.wrongItems.count)개")
                    }
                    .disabled(store.wrongItems.isEmpty)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // 왼쪽: 앱 아이콘 / 오른쪽: 진도 요약 + 설정
                ToolbarItem(placement: .topBarLeading) {
                    Text("あ")
                        .font(.system(size: 22, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(
                            LinearGradient(colors: [Color(red: 0.18, green: 0.55, blue: 1), Color(red: 0, green: 0.38, blue: 0.88)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .accessibilityLabel("にほんご")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 6) {
                        MiniStats(level: level)
                        Button { showSettings = true } label: {
                            Image(systemName: "gearshape").font(.title3)
                        }
                        .accessibilityLabel("설정")
                    }
                }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView().environmentObject(store)
            }
            .alert(store.updateMessage ?? "", isPresented: Binding(
                get: { store.updateMessage != nil },
                set: { if !$0 { store.clearUpdateMessage() } })) {
                Button("확인", role: .cancel) {}
            }
            // 앱을 열 때 자동으로 새 문제 확인 (6시간에 한 번)
            .task { await store.checkForUpdates() }
            .refreshable { await store.checkForUpdates(force: true) }
        }
    }
}

private struct MenuRow: View {
    let icon: String
    let color: Color
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(color.gradient, in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

/// 상단 진도 요약 (외운 단어 · 정답률 · 푼 회화)
private struct MiniStats: View {
    @EnvironmentObject private var store: DataStore
    let level: JLPTLevel

    var body: some View {
        let words = store.words(for: level).count
        let phrases = store.phrases(for: level).count
        HStack(spacing: 0) {
            stat("\(store.knownCount(for: level))/\(words)", "외운 단어")
            Divider().frame(height: 22)
            stat(store.accuracy(for: level).map { "\(Int($0 * 100))%" } ?? "-", "정답률")
            Divider().frame(height: 22)
            stat("\(phrases - store.unseenCount(for: level))/\(phrases)", "푼 회화")
        }
        .padding(.vertical, 4)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 0) {
            Text(value).font(.caption.weight(.bold)).monospacedDigit()
            Text(label).font(.system(size: 9)).foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 6)
    }
}

/// 오늘의 회화 표현 카드
/// 한눈에: 제목·날짜·레벨 → 일본어(크게) + 발음 → 뜻 → 상황 → [해설 · 단어] 접기
private struct TodayPhraseCard: View {
    let phrase: PhraseQuestion
    @State private var expanded = false

    /// "길을 물을 때 \"역은 어디예요?\"" → "길을 물을 때"
    private var context: String {
        phrase.situation.replacingOccurrences(of: #""[^"]*""#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("오늘의 회화 표현").font(.footnote.weight(.bold)).foregroundStyle(Color.accentColor)
                Text(Date.now, format: .dateTime.month().day()).font(.footnote).foregroundStyle(.secondary)
                Spacer()
                Text([phrase.category, phrase.level.rawValue].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 9).padding(.vertical, 3)
                    .background(Color(.systemBackground), in: Capsule())
            }

            HStack(alignment: .bottom) {
                FuriganaText(phrase.answer, font: .title2.weight(.bold), rubyFont: .footnote, rubyGap: 3)
                Spacer(minLength: 8)
                SpeakButton(text: Furigana.plain(phrase.answer))
            }
            .padding(.top, 8)

            if let tr = phrase.translations?[phrase.answer] {
                Text(tr).font(.callout.weight(.semibold)).padding(.top, 2)
            }
            if !context.isEmpty {
                Text(context).font(.footnote).foregroundStyle(.secondary).padding(.top, 2)
            }

            Divider().padding(.top, 12)
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
            } label: {
                HStack {
                    Text("해설 · 단어")
                    Spacer()
                    Image(systemName: "chevron.right").rotationEffect(.degrees(expanded ? 90 : 0))
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .frame(minHeight: 40)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if expanded {
                // 해설: 흰 상자 하나
                Text("해설").font(.caption.weight(.bold)).foregroundStyle(.secondary).padding(.top, 4)
                FuriganaInlineText(phrase.explanation, font: .subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 12))
                    .padding(.top, 6)

                // 단어: 품사 | 단어 | 뜻 을 한 줄씩
                if let vocab = phrase.vocab, !vocab.isEmpty {
                    Text("단어").font(.caption.weight(.bold)).foregroundStyle(.secondary).padding(.top, 12)
                    VStack(spacing: 0) {
                        ForEach(Array(vocab.enumerated()), id: \.offset) { i, v in
                            if i > 0 { Divider() }
                            HStack(spacing: 8) {
                                PosBadge(pos: v.pos)
                                    .frame(width: 62, alignment: .leading)
                                FuriganaInlineText(v.word, font: .subheadline.weight(.bold))
                                Spacer(minLength: 8)
                                Text(v.meaning).font(.footnote).foregroundStyle(.secondary)
                                    .multilineTextAlignment(.trailing)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                        }
                    }
                    .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 12))
                    .padding(.top, 6)
                }
                Spacer().frame(height: 12)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 4)
        .background(
            LinearGradient(colors: [Color.accentColor.opacity(0.14), Color.accentColor.opacity(0.05)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 18)
        )
        .padding(.top, 14)
    }
}

/// 설정 (홈 화면 오른쪽 위 톱니바퀴)
struct SettingsView: View {
    @EnvironmentObject private var store: DataStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("showFurigana") private var showFurigana = true
    @AppStorage("autoSpeak") private var autoSpeak = false
    @State private var showResetAlert = false

    var body: some View {
        NavigationStack {
            Form {
                Section("표시") {
                    Toggle("한자 위에 후리가나 표시", isOn: $showFurigana)
                    Toggle("발음 자동 재생", isOn: $autoSpeak)
                }
                if DataStore.remotePhrasesURL != nil {
                    Section("문제 업데이트") {
                        Button {
                            Task { await store.checkForUpdates(force: true) }
                        } label: {
                            HStack {
                                Label("새 문제 확인", systemImage: "arrow.down.circle")
                                Spacer()
                                if store.isUpdating { ProgressView() }
                                else { Text("v\(store.phrasesVersion)").foregroundStyle(.secondary) }
                            }
                        }
                        Text("회화 \(store.phrases.count)문제 · 단어 \(store.words.count)개")
                            .foregroundStyle(.secondary)
                    }
                }
                Section {
                    Button("학습 기록 초기화", role: .destructive) { showResetAlert = true }
                }
            }
            .navigationTitle("설정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("완료") { dismiss() } }
            }
            .alert("모든 학습 기록을 지울까요?", isPresented: $showResetAlert) {
                Button("초기화", role: .destructive) { store.resetProgress() }
                Button("취소", role: .cancel) {}
            }
        }
    }
}

#Preview {
    ContentView().environmentObject(DataStore())
}
