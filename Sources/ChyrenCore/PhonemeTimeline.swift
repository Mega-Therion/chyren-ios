import Foundation

/// A word/phoneme interval returned by Chyren's Kokoro af_heart speech service.
/// All times are relative to the exact audio buffer returned in the same response.
public struct SpeechSpan: Codable, Equatable, Identifiable, Sendable {
    public let startMs: Double
    public let endMs: Double
    public let mouth: String
    public let phoneme: String
    public let word: String

    public var id: String { "\(startMs)-\(endMs)-\(phoneme)-\(word)" }

    public init(startMs: Double, endMs: Double, mouth: String, phoneme: String, word: String) {
        self.startMs = startMs
        self.endMs = endMs
        self.mouth = mouth
        self.phoneme = phoneme
        self.word = word
    }

    public func offset(by milliseconds: Double) -> SpeechSpan {
        SpeechSpan(
            startMs: startMs + milliseconds,
            endMs: endMs + milliseconds,
            mouth: mouth,
            phoneme: phoneme,
            word: word
        )
    }
}

/// Maps the playback clock to the server-produced phoneme graph. It deliberately
/// does not estimate lip positions from text or wall-clock time.
public enum PhonemeTimeline {
    public static func activeIndex(in spans: [SpeechSpan], at timeMs: Double) -> Int? {
        guard timeMs.isFinite, timeMs >= 0 else { return nil }
        return spans.firstIndex { timeMs >= $0.startMs && timeMs < $0.endMs }
    }

    public static func activeSpan(in spans: [SpeechSpan], at timeMs: Double) -> SpeechSpan? {
        guard let index = activeIndex(in: spans, at: timeMs) else { return nil }
        return spans[index]
    }

    /// Returns the interval's normalized horizontal bounds within the complete
    /// audio timeline. This preserves real duration and silence gaps in the graph.
    public static func normalizedBounds(
        for span: SpeechSpan,
        timelineStartMs: Double,
        timelineEndMs: Double
    ) -> ClosedRange<Double>? {
        guard timelineStartMs.isFinite,
              timelineEndMs.isFinite,
              timelineEndMs > timelineStartMs,
              span.startMs.isFinite,
              span.endMs.isFinite,
              span.endMs > span.startMs,
              span.startMs >= timelineStartMs,
              span.endMs <= timelineEndMs else { return nil }
        let duration = timelineEndMs - timelineStartMs
        let start = (span.startMs - timelineStartMs) / duration
        let end = (span.endMs - timelineStartMs) / duration
        guard start.isFinite, end.isFinite, start >= 0, end <= 1, end > start else { return nil }
        return start...end
    }

    public static func validated(_ spans: [SpeechSpan]) -> [SpeechSpan] {
        spans
            .filter { $0.startMs.isFinite && $0.endMs.isFinite && $0.startMs >= 0 && $0.endMs > $0.startMs }
            .sorted { $0.startMs < $1.startMs }
    }
}
