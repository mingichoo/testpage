import SwiftUI

/// 예문 한 칸: 번호 | 일본어(후리가나) + 바로 아래 한국어 해석 | 발음 버튼
/// 예문마다 배경 상자를 나눠서 어떤 문장의 해석인지 헷갈리지 않게
struct ExampleRow: View {
    let index: Int
    let example: Example

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Text("\(index)")
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Circle().fill(Color.accentColor))
            VStack(alignment: .leading, spacing: 3) {
                FuriganaText(example.ja, font: .body, rubyFont: .caption, rubyGap: 2, lineSpacing: 4)
                Text(example.ko).font(.footnote).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            SpeakButton(text: Furigana.plain(example.ja), size: .body)
        }
        .padding(.leading, 10)
        .padding(.vertical, 10)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }
}
