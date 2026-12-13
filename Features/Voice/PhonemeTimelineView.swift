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

    private var timelineStartMs: Double { spans.first?.startMs ?? 0 }
    private var timelineEndMs: Double { spans.last?.endMs ?? 0 }

    var body: some View {
        if !spans.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Eyebrow(text: "KOKORO af_heart · AUDIO-TIMED CUES")
                    Spacer()
                    if let activeIndex, spans.indices.contains(activeIndex) {
                        Text("\(spans[activeIndex].phoneme) · \(spans[activeIndex].mouth.uppercased())")
                            .font(.custom("Geist", size: 10, relativeTo: .caption))
                            .foregroundStyle(ChyrenTheme.gold)
                    }
                }
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        ForEach(Array(spans.enumerated()), id: \.offset) { index, span in
                            let bounds = PhonemeTimeline.normalizedBounds(
                                for: span,
                                timelineStartMs: timelineStartMs,
                                timelineEndMs: timelineEndMs
                            )
                            let start = bounds?.lowerBound ?? 0
                            let end = bounds?.upperBound ?? 0
                            Capsule()
                                .fill(color(for: span.mouth).opacity(activeIndex == index ? 1 : 0.42))
                                .frame(
                                    width: max(1, CGFloat(end - start) * proxy.size.width),
                                    height: activeIndex == index ? 15 : 8
                                )
                                .offset(x: CGFloat(start) * proxy.size.width)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .clipped()
                }
                .frame(height: 18)
                HStack {
                    Text(activeIndex.flatMap { spans.indices.contains($0) ? spans[$0].word : nil } ?? "Audio timeline")
                        .font(.custom("Geist", size: 12, relativeTo: .caption))
                        .foregroundStyle(ChyrenTheme.ink)
                        .lineLimit(1)
                    Spacer()
                    Text("\(spans.count) timed cue spans")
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
            return "Kokoro af_heart audio timeline, \(spans.count) timed spans."
        }
        return "Kokoro af_heart audio timeline. Current word \(activeSpan.word), phoneme \(activeSpan.phoneme), mouth shape \(activeSpan.mouth)."
    }
}
