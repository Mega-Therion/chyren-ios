import SwiftUI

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
                    Eyebrow(text: "AUDIO-SYNCED PHONEME CUES")
                    Spacer()
                    if let activeIndex, spans.indices.contains(activeIndex) {
                        Text("\(spans[activeIndex].phoneme) · \(spans[activeIndex].mouth.uppercased())")
                            .font(.custom("Geist", size: 10, relativeTo: .caption))
                            .foregroundStyle(ChyrenTheme.gold)
                    }
                }
                GeometryReader { proxy in
                    let step = max(1, Int(ceil(Double(spans.count) / 48.0)))
                    let displayIndices = Array(Swift.stride(from: 0, to: spans.count, by: step))
                    HStack(spacing: 2) {
                        ForEach(displayIndices, id: \.self) { index in
                            let span = spans[index]
                            let isActive = activeIndex.map { $0 >= index && $0 < min(index + step, spans.count) } ?? false
                            Capsule()
                                .fill(color(for: span.mouth).opacity(isActive ? 1 : 0.42))
                                .frame(width: max(3, proxy.size.width / CGFloat(displayIndices.count) - 2))
                                .frame(maxHeight: isActive ? 15 : 8, alignment: .center)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                }
                .frame(height: 16)
                HStack {
                    Text(activeIndex.flatMap { spans.indices.contains($0) ? spans[$0].word : nil } ?? "Audio timeline")
                        .font(.custom("Geist", size: 12, relativeTo: .caption))
                        .foregroundStyle(ChyrenTheme.ink)
                        .lineLimit(1)
                    Spacer()
                    Text("\(spans.count) cue spans")
                        .font(.custom("Geist", size: 10, relativeTo: .caption2))
                        .foregroundStyle(ChyrenTheme.muted)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(ChyrenTheme.surface.opacity(0.82), in: RoundedRectangle(cornerRadius: 14))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilitySummary)
        }
    }

    private var accessibilitySummary: String {
        guard let activeSpan = activeIndex.flatMap({ spans.indices.contains($0) ? spans[$0] : nil }) else {
            return "Kokoro phoneme timeline, \(spans.count) timed spans."
        }
        return "Kokoro phoneme timeline. Current word \(activeSpan.word), phoneme \(activeSpan.phoneme), mouth shape \(activeSpan.mouth)."
    }
}
