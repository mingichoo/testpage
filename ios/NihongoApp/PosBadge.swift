import SwiftUI

/// 품사 표시 (명사 / 동사 / い형용사 / な형용사 / 부사 / 조사 / 문형 …)
struct PosBadge: View {
    let pos: String

    var body: some View {
        Text(pos)
            .font(.caption2.weight(.bold))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .foregroundStyle(color)
            .background(color.opacity(0.14), in: Capsule())
            .fixedSize()
    }

    private var color: Color {
        switch pos {
        case "명사", "대명사": return .blue
        case "동사": return .green
        case "い형용사", "な형용사": return .orange
        case "부사": return .purple
        case "조사": return .pink
        case "문형", "표현", "인사말": return .teal
        default: return .gray
        }
    }
}
