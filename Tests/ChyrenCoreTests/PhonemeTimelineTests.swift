import XCTest
@testable import ChyrenCore

final class PhonemeTimelineTests: XCTestCase {
    private let spans = [
        SpeechSpan(startMs: 0, endMs: 80, mouth: "ah", phoneme: "AA", word: "Hello"),
        SpeechSpan(startMs: 80, endMs: 160, mouth: "ee", phoneme: "EH", word: "there")
    ]

    func testUsesHalfOpenIntervals() {
        XCTAssertEqual(PhonemeTimeline.activeIndex(in: spans, at: 0), 0)
        XCTAssertEqual(PhonemeTimeline.activeIndex(in: spans, at: 79.9), 0)
        XCTAssertEqual(PhonemeTimeline.activeIndex(in: spans, at: 80), 1)
        XCTAssertNil(PhonemeTimeline.activeIndex(in: spans, at: 160))
    }

    func testRejectsInvalidTimes() {
        XCTAssertNil(PhonemeTimeline.activeIndex(in: spans, at: -1))
        XCTAssertNil(PhonemeTimeline.activeIndex(in: spans, at: .nan))
        XCTAssertNil(PhonemeTimeline.activeIndex(in: spans, at: .infinity))
    }

    func testValidationAcceptsOrderedNonOverlappingGraphAndPreservesSilence() throws {
        XCTAssertEqual(try PhonemeTimeline.validate(spans, durationMs: 180), spans)
        XCTAssertNil(PhonemeTimeline.activeIndex(in: spans, at: 170))
    }

    func testValidationRejectsNegativeAndZeroLengthCues() {
        XCTAssertThrowsError(try PhonemeTimeline.validate([SpeechSpan(startMs: -1, endMs: 10, mouth: "ah", phoneme: "a", word: "bad")]))
        XCTAssertThrowsError(try PhonemeTimeline.validate([SpeechSpan(startMs: 10, endMs: 10, mouth: "ah", phoneme: "a", word: "bad")]))
    }

    func testValidationRejectsNonMonotonicAndOverlappingCues() {
        let nonMonotonic = [
            SpeechSpan(startMs: 50, endMs: 70, mouth: "ah", phoneme: "a", word: "a"),
            SpeechSpan(startMs: 10, endMs: 20, mouth: "ee", phoneme: "i", word: "b")
        ]
        let overlap = [
            SpeechSpan(startMs: 0, endMs: 80, mouth: "ah", phoneme: "a", word: "a"),
            SpeechSpan(startMs: 70, endMs: 100, mouth: "ee", phoneme: "i", word: "b")
        ]
        XCTAssertThrowsError(try PhonemeTimeline.validate(nonMonotonic))
        XCTAssertThrowsError(try PhonemeTimeline.validate(overlap))
    }

    func testValidationRejectsUnknownMouthAndDurationOverrun() {
        XCTAssertThrowsError(try PhonemeTimeline.validate([SpeechSpan(startMs: 0, endMs: 20, mouth: "surprise", phoneme: "?", word: "bad")]))
        XCTAssertThrowsError(try PhonemeTimeline.validate(spans, durationMs: 100))
    }

    func testInvalidGraphsDoNotLeakIntoDisplayFallback() {
        let bad = [SpeechSpan(startMs: 0, endMs: -1, mouth: "ah", phoneme: "a", word: "bad")]
        XCTAssertTrue(PhonemeTimeline.validated(bad).isEmpty)
    }

    func testOffsetsPreserveShapeAndShiftBothEdges() {
        let shifted = spans[0].offset(by: 125.5)
        XCTAssertEqual(shifted.startMs, 125.5)
        XCTAssertEqual(shifted.endMs, 205.5)
        XCTAssertEqual(shifted.mouth, "ah")
        XCTAssertEqual(shifted.phoneme, "AA")
        XCTAssertEqual(shifted.word, "Hello")
    }

    func testNormalizedGraphWidthsReflectActualCueDurations() throws {
        let short = SpeechSpan(startMs: 0, endMs: 50, mouth: "ah", phoneme: "AA", word: "a")
        let long = SpeechSpan(startMs: 50, endMs: 250, mouth: "ee", phoneme: "IY", word: "long")
        let shortBounds = try XCTUnwrap(PhonemeTimeline.normalizedBounds(for: short, timelineStartMs: 0, timelineEndMs: 250))
        let longBounds = try XCTUnwrap(PhonemeTimeline.normalizedBounds(for: long, timelineStartMs: 0, timelineEndMs: 250))
        XCTAssertEqual(shortBounds.lowerBound, 0, accuracy: 0.0001)
        XCTAssertEqual(shortBounds.upperBound, 0.2, accuracy: 0.0001)
        XCTAssertEqual(longBounds.lowerBound, 0.2, accuracy: 0.0001)
        XCTAssertEqual(longBounds.upperBound, 1, accuracy: 0.0001)
    }

    func testNormalizedGraphPreservesSilenceGaps() throws {
        let cue = SpeechSpan(startMs: 100, endMs: 200, mouth: "ah", phoneme: "AA", word: "gap")
        let bounds = try XCTUnwrap(PhonemeTimeline.normalizedBounds(for: cue, timelineStartMs: 0, timelineEndMs: 400))
        XCTAssertEqual(bounds.lowerBound, 0.25, accuracy: 0.0001)
        XCTAssertEqual(bounds.upperBound, 0.5, accuracy: 0.0001)
    }

    func testNormalizedGraphRejectsInvalidTimelineAndOutOfRangeCue() {
        let cue = SpeechSpan(startMs: 10, endMs: 20, mouth: "ah", phoneme: "AA", word: "bad")
        XCTAssertNil(PhonemeTimeline.normalizedBounds(for: cue, timelineStartMs: 10, timelineEndMs: 10))
        XCTAssertNil(PhonemeTimeline.normalizedBounds(for: cue, timelineStartMs: 0, timelineEndMs: 15))
    }

    func testSpeechChunksRespectGatewayAndFirstChunkLimits() {
        let chunks = SpeechTextChunker.split(String(repeating: "A calm voice follows the audio clock. ", count: 18))
        XCTAssertGreaterThan(chunks.count, 1)
        XCTAssertLessThanOrEqual(chunks[0].utf16.count, 72)
        XCTAssertTrue(chunks.allSatisfy { $0.utf16.count <= 140 })
    }

    func testSpeechChunkerRemovesCodeAndCitationMarkers() {
        let chunks = SpeechTextChunker.split("Answer [2] clearly. ```swift\nlet x = 1\n``` Then continue.")
        let joined = chunks.joined(separator: " ")
        XCTAssertFalse(joined.contains("[2]"))
        XCTAssertFalse(joined.contains("let x"))
        XCTAssertTrue(joined.contains("Answer clearly."))
        XCTAssertTrue(joined.contains("Then continue."))
    }

    func testDecodesFractionalMillisecondBoundariesFromLiveSpeechReceipt() throws {
        let json = #"{\"startMs\":70.8,\"endMs\":141.5,\"mouth\":\"teeth\",\"phoneme\":\"l\",\"word\":\"clean\"}"#
        let span = try JSONDecoder().decode(SpeechSpan.self, from: Data(json.utf8))
        XCTAssertEqual(span.startMs, 70.8, accuracy: 0.0001)
        XCTAssertEqual(span.endMs, 141.5, accuracy: 0.0001)
        XCTAssertEqual(span.mouth, "teeth")
        XCTAssertEqual(span.phoneme, "l")
        XCTAssertEqual(span.word, "clean")
    }
}
