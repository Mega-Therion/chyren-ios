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

    func testValidationDropsInvalidSpansAndSorts() {
        let input = [
            SpeechSpan(startMs: 80, endMs: 160, mouth: "ee", phoneme: "EH", word: "there"),
            SpeechSpan(startMs: 10, endMs: 10, mouth: "x", phoneme: "?", word: "bad"),
            SpeechSpan(startMs: 0, endMs: 80, mouth: "ah", phoneme: "AA", word: "Hello")
        ]
        XCTAssertEqual(PhonemeTimeline.validated(input), spans)
    }

    func testOffsetsPreserveShapeAndShiftBothEdges() {
        let shifted = spans[0].offset(by: 125.5)
        XCTAssertEqual(shifted.startMs, 125.5)
        XCTAssertEqual(shifted.endMs, 205.5)
        XCTAssertEqual(shifted.mouth, "ah")
        XCTAssertEqual(shifted.phoneme, "AA")
        XCTAssertEqual(shifted.word, "Hello")
    }

    func testSpeechChunksRespectGatewayAndFirstChunkLimits() {
        let source = String(repeating: "A calm voice follows the audio clock. ", count: 18)
        let chunks = SpeechTextChunker.split(source)
        XCTAssertGreaterThan(chunks.count, 1)
        XCTAssertLessThanOrEqual(chunks[0].utf16.count, 72)
        XCTAssertTrue(chunks.allSatisfy { $0.utf16.count <= 140 })
    }

    func testSpeechChunkerRemovesCodeAndCitationMarkers() {
        let chunks = SpeechTextChunker.split("Answer [2] clearly. ```swift\\nlet x = 1\\n``` Then continue.")
        let joined = chunks.joined(separator: " ")
        XCTAssertFalse(joined.contains("[2]"))
        XCTAssertFalse(joined.contains("let x"))
        XCTAssertTrue(joined.contains("Answer clearly."))
        XCTAssertTrue(joined.contains("Then continue."))
    }

    func testCodableMatchesGatewayFieldNames() throws {
        let data = try JSONEncoder().encode(spans[0])
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(json["startMs"] as? Double, 0)
        XCTAssertEqual(json["endMs"] as? Double, 80)
        XCTAssertEqual(json["mouth"] as? String, "ah")
        XCTAssertEqual(json["phoneme"] as? String, "AA")
        XCTAssertEqual(json["word"] as? String, "Hello")
    }
}
