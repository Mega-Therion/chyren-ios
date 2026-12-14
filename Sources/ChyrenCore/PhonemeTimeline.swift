import Foundation

public struct SpeechSpan: Codable, Equatable, Identifiable, Sendable {
    public let startMs: Double
    public let endMs: Double
    public let mouth: String
    public let phoneme: String
    public let word: String
    public var id: String { "\(startMs)-\(endMs)-\(phoneme)-\(word)" }

    public init(startMs: Double, endMs: Double, mouth: String, phoneme: String, word: String) {
        self.startMs = startMs; self.endMs = endMs; self.mouth = mouth; self.phoneme = phoneme; self.word = word
    }

    public func offset(by milliseconds: Double) -> SpeechSpan {
        SpeechSpan(startMs: startMs + milliseconds, endMs: endMs + milliseconds, mouth: mouth, phoneme: phoneme, word: word)
    }
}

public enum SpeechCueValidationError: Error, Equatable, CustomStringConvertible {
    case empty, invalidDuration
    case nonFinite(index: Int), negativeStart(index: Int), nonPositiveDuration(index: Int)
    case nonMonotonic(index: Int), overlap(index: Int), unsupportedMouth(index: Int, mouth: String), exceedsAudioDuration(index: Int)

    public var description: String {
        switch self {
        case .empty: return "Speech cue graph is empty."
        case .invalidDuration: return "Audio duration is invalid."
        case .nonFinite(let i): return "Cue \(i) contains a non-finite timestamp."
        case .negativeStart(let i): return "Cue \(i) starts before audio time zero."
        case .nonPositiveDuration(let i): return "Cue \(i) has zero or negative duration."
        case .nonMonotonic(let i): return "Cue \(i) is not in monotonic timestamp order."
        case .overlap(let i): return "Cue \(i) overlaps the preceding cue."
        case .unsupportedMouth(let i, let mouth): return "Cue \(i) has unsupported mouth class '\(mouth)'."
        case .exceedsAudioDuration(let i): return "Cue \(i) extends beyond the returned audio."
        }
    }
}

public enum PhonemeTimeline {
    public static let supportedMouths: Set<String> = ["closed", "ah", "ee", "oh", "oo", "fv", "th", "teeth"]

    public static func activeIndex(in spans: [SpeechSpan], at timeMs: Double) -> Int? {
        guard timeMs.isFinite, timeMs >= 0 else { return nil }
        return spans.firstIndex { timeMs >= $0.startMs && timeMs < $0.endMs }
    }

    public static func activeSpan(in spans: [SpeechSpan], at timeMs: Double) -> SpeechSpan? {
        guard let index = activeIndex(in: spans, at: timeMs) else { return nil }
        return spans[index]
    }

    /// Validate in source order. Never sort or silently drop bad cues; that can desync mouth and audio.
    public static func validate(_ spans: [SpeechSpan], durationMs: Double? = nil) throws -> [SpeechSpan] {
        guard !spans.isEmpty else { throw SpeechCueValidationError.empty }
        if let durationMs, (!durationMs.isFinite || durationMs <= 0) { throw SpeechCueValidationError.invalidDuration }
        var previousStart = -Double.infinity
        var previousEnd = 0.0
        for (index, span) in spans.enumerated() {
            guard span.startMs.isFinite, span.endMs.isFinite else { throw SpeechCueValidationError.nonFinite(index: index) }
            guard span.startMs >= 0 else { throw SpeechCueValidationError.negativeStart(index: index) }
            guard span.endMs > span.startMs else { throw SpeechCueValidationError.nonPositiveDuration(index: index) }
            guard span.startMs >= previousStart else { throw SpeechCueValidationError.nonMonotonic(index: index) }
            if index > 0 && span.startMs < previousEnd { throw SpeechCueValidationError.overlap(index: index) }
            guard supportedMouths.contains(span.mouth.lowercased()) else { throw SpeechCueValidationError.unsupportedMouth(index: index, mouth: span.mouth) }
            if let durationMs, span.endMs > durationMs + 1.0 { throw SpeechCueValidationError.exceedsAudioDuration(index: index) }
            previousStart = span.startMs
            previousEnd = span.endMs
        }
        return spans
    }

    /// Display-only compatibility convenience. Playback callers must use throwing validate().
    public static func validated(_ spans: [SpeechSpan]) -> [SpeechSpan] { (try? validate(spans)) ?? [] }

    public static func normalizedBounds(for span: SpeechSpan, timelineStartMs: Double, timelineEndMs: Double) -> ClosedRange<Double>? {
        guard timelineStartMs.isFinite, timelineEndMs.isFinite, timelineEndMs > timelineStartMs,
              span.startMs.isFinite, span.endMs.isFinite, span.endMs > span.startMs,
              span.startMs >= timelineStartMs, span.endMs <= timelineEndMs else { return nil }
        let duration = timelineEndMs - timelineStartMs
        let start = (span.startMs - timelineStartMs) / duration
        let end = (span.endMs - timelineStartMs) / duration
        guard start.isFinite, end.isFinite, start >= 0, end <= 1, end > start else { return nil }
        return start...end
    }
}
