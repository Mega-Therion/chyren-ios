import SwiftUI
import ChyrenCore

struct PhonemeTimelineView: View {
    let spans: [SpeechSpan]
    let activeIndex: Int?

    private func color(for mouth: String) -> Color {
        switch mouth.lowercased() {
        case "ah", "oh", "oo": return ChyrenTheme.gold
        case "ee", "fv", "th", "teeth": return ChyrenTheme.cyan
        default: return ChyrenTheme.muted
        }
    }

    var body: some View {
        if !spans.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Eyebrow(text: "KOKORO PHONEME CLOCK")
                    Spacer()
                    if let activeIndex, spans.indices.contains(activeIndex) {
                        Text("\(spans[activeIndex].phoneme) · \(spans[activeIndex].mouth.uppercased())")
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(ChyrenTheme.gold)
                    }
                }
                GeometryReader { proxy in
                    HStack(spacing: 2) {
                        ForEach(Array(spans.prefix(48).enumerated()), id: \.element.id) { index, span in
                            Capsule()
                                .fill(color(for: span.mouth).opacity(index == activeIndex ? 1 : 0.42))
                                .frame(width: max(3, proxy.size.width / CGFloat(min(spans.count, 48)) - 2))
                                .frame(maxHeight: index == activeIndex ? 15 : 8, alignment: .center)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                }
                .frame(height: 16)
                HStack {
                    Text(activeIndex.flatMap { spans.indices.contains($0) ? spans[$0].word : nil } ?? "Audio timeline")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(ChyrenTheme.ink)
                        .lineLimit(1)
                    Spacer()
                    Text("\(spans.count) timed spans")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(ChyrenTheme.muted)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(ChyrenTheme.surface.opacity(0.82), in: RoundedRectangle(cornerRadius: 14))
        }
    }
}
