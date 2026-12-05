import SwiftUI

/// 단어 암기 카드: 탭하면 뒤집기 → "몰라요 / 외웠어요"
struct FlashcardView: View {
    @EnvironmentObject private var store: DataStore
    let level: JLPTLevel

    @AppStorage("autoSpeak") private var autoSpeak = false
    @State private var onlyUnknown = false
    @State private var cards: [Word] = []
    @State private var index = 0
    @State private var flipped = false
    @State private var knewCount = 0

    var body: some View {
        VStack(spacing: 20) {
            Toggle("모르는 단어만 보기", isOn: $onlyUnknown)
                .padding(.horizontal)
                .onChange(of: onlyUnknown) { _, _ in restart() }

            if cards.isEmpty {
                Spacer()
                ContentUnavailableMessage(text: onlyUnknown ? "모든 단어를 외웠어요! 🎉" : "단어가 없어요")
                Spacer()
            } else if index >= cards.count {
                Spacer()
                VStack(spacing: 12) {
                    Text("한 바퀴 완료!").font(.title.weight(.bold))
                    Text("\(cards.count)개 중 \(knewCount)개를 알고 있었어요")
                        .foregroundStyle(.secondary)
                    Button("다시 하기") { restart() }
                        .buttonStyle(.borderedProminent)
                        .padding(.top)
                }
                Spacer()
            } else {
                Text("\(index + 1) / \(cards.count)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)

                card(cards[index])
                    .onTapGesture {
                        withAnimation(.spring(duration: 0.35)) { flipped.toggle() }
                    }

                HStack(spacing: 12) {
                    answerButton("몰라요", color: .red, known: false)
                    answerButton("외웠어요", color: .green, known: true)
                }
                .padding(.horizontal)
            }
        }
        .padding(.vertical)
        .navigationTitle("\(level == .all ? "통합" : level.rawValue) 단어 암기")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if cards.isEmpty { restart() } }
        .onChange(of: index) { _, _ in speakIfNeeded() }
    }

    private func card(_ word: Word) -> some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 24)
                .fill(flipped ? Color.accentColor.opacity(0.12) : Color(.secondarySystemBackground))

            VStack(spacing: 14) {
                // 한자 위에 후리가나 (홈 화면에서 끄고 켤 수 있음)
                FuriganaText(word.display,
                             font: .system(size: 52, weight: .bold),
                             rubyFont: .title2,
                             alignment: .center,
                             rubyGap: 8)

                if flipped {
                    Text(word.meaning).font(.title2.weight(.bold))
                    if let ex = word.examples?.first {
                        VStack(spacing: 4) {
                            FuriganaText(ex.ja, font: .callout, alignment: .center)
                            Text(ex.ko).font(.callout).foregroundStyle(.secondary)
                        }
                        .padding(.top, 8)
                    }
                } else {
                    Text("탭해서 뜻 보기").font(.footnote).foregroundStyle(.tertiary)
                }
                // 맨 아래 가운데: 발음 버튼 (크게)
                SpeakButton(text: word.kana, size: .system(size: 34))
                    .frame(minWidth: 60, minHeight: 60)
                    .padding(.top, 4)
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // 왼쪽 위: 품사 (앞면·뒷면 모두 같은 자리)
            if let pos = word.pos {
                PosBadge(pos: pos)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 16)
                    .padding(.top, 16)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 320, maxHeight: 360)
        .padding(.horizontal)
    }

    private func answerButton(_ title: String, color: Color, known: Bool) -> some View {
        Button {
            store.setKnown(cards[index], known)
            if known { knewCount += 1 }
            flipped = false
            withAnimation { index += 1 }
        } label: {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 52)
        }
        .buttonStyle(.borderedProminent)
        .tint(color)
    }

    private func restart() {
        let all = store.words(for: level)
        cards = (onlyUnknown ? all.filter { !store.knownWords.contains($0.id) } : all).shuffled()
        index = 0
        knewCount = 0
        flipped = false
        speakIfNeeded()
    }

    private func speakIfNeeded() {
        guard autoSpeak, index < cards.count else { return }
        Speaker.shared.speak(cards[index].kana)
    }
}

struct ContentUnavailableMessage: View {
    let text: String
    var body: some View {
        Text(text).font(.title3).foregroundStyle(.secondary)
    }
}
