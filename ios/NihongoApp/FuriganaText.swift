import SwiftUI

/// 한자 위에 후리가나를 올려서 보여주는 텍스트
/// 사용: FuriganaText("[駅|えき]はどこですか", font: .title2)
struct FuriganaText: View {
    let text: String
    var font: Font = .body
    var rubyFont: Font = .caption2
    var alignment: HorizontalAlignment = .leading
    /// 후리가나와 한자 사이 간격
    var rubyGap: CGFloat = 3
    /// 줄과 줄 사이 간격
    var lineSpacing: CGFloat = 4

    @AppStorage("showFurigana") private var showFurigana = true

    init(_ text: String, font: Font = .body, rubyFont: Font = .caption2, alignment: HorizontalAlignment = .leading, rubyGap: CGFloat = 3, lineSpacing: CGFloat = 4) {
        self.text = text
        self.font = font
        self.rubyFont = rubyFont
        self.alignment = alignment
        self.rubyGap = rubyGap
        self.lineSpacing = lineSpacing
    }

    var body: some View {
        let pieces = Furigana.pieces(text)
        FlowLayout(alignment: alignment, lineSpacing: lineSpacing) {
            ForEach(Array(pieces.enumerated()), id: \.offset) { _, piece in
                VStack(spacing: rubyGap) {
                    if showFurigana {
                        // 후리가나가 없는 글자도 같은 높이를 차지해서 줄이 맞도록
                        Text(piece.ruby ?? " ")
                            .font(rubyFont)
                            .fontWeight(.semibold)
                            .foregroundStyle(.primary)
                            .opacity(piece.ruby == nil ? 0 : 1)
                            .lineLimit(1)
                            .fixedSize()
                    }
                    Text(piece.base)
                        .font(font)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
        }
        .fontDesign(.serif)   // 일본어는 단어 퀴즈 카드와 같은 명조체로 통일
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Furigana.plain(text))
    }
}

/// 줄바꿈되는 가로 배치 (iOS 16+)
struct FlowLayout: Layout {
    var alignment: HorizontalAlignment = .leading
    var spacing: CGFloat = 0
    var lineSpacing: CGFloat = 2

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = makeRows(maxWidth: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width.map { min($0, width) } ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = makeRows(maxWidth: bounds.width, subviews: subviews)
        var y = bounds.minY
        for row in rows {
            var x: CGFloat
            switch alignment {
            case .center: x = bounds.minX + (bounds.width - row.width) / 2
            case .trailing: x = bounds.maxX - row.width
            default: x = bounds.minX
            }
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                // 아래쪽 정렬 → 본문 글자의 기준선이 맞음
                subviews[index].place(at: CGPoint(x: x, y: y + row.height - size.height),
                                      proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + lineSpacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func makeRows(maxWidth: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for (i, view) in subviews.enumerated() {
            let size = view.sizeThatFits(.unspecified)
            let needed = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if needed > maxWidth, !current.indices.isEmpty {
                rows.append(current)
                current = Row()
            }
            current.width = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.indices.append(i)
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 20) {
        FuriganaText("[駅|えき]までどうやって[行|い]けばいいですか", font: .title2)
        FuriganaText("[食|た]べる", font: .system(size: 52, weight: .bold), rubyFont: .title3, alignment: .center)
            .frame(maxWidth: .infinity)
    }
    .padding()
}

/// 후리가나를 한자 옆에 괄호로 붙이는 텍스트: 言(い)って
/// 좁은 칸·큰 글씨처럼 위에 올리면 겹치는 곳에 사용
struct FuriganaInlineText: View {
    let text: String
    var font: Font = .body

    @AppStorage("showFurigana") private var showFurigana = true

    init(_ text: String, font: Font = .body) {
        self.text = text
        self.font = font
    }

    var body: some View {
        var result = AttributedString()
        for piece in Furigana.pieces(text) {
            result += AttributedString(piece.base)
            if showFurigana, let ruby = piece.ruby {
                var yomi = AttributedString("(\(ruby))")
                yomi.font = .system(size: 14, weight: .medium)
                yomi.foregroundColor = .primary
                result += yomi
            }
        }
        return Text(result).font(font).fontDesign(.serif)
            .accessibilityLabel(Furigana.plain(text))
    }
}
