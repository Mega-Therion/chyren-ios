import XCTest
@testable import ChyrenCore

private actor DelayedVoiceResponse {
    private var continuation: CheckedContinuation<UInt64, Never>?
    private var readyContinuation: CheckedContinuation<Void, Never>?
    private var isReady = false

    func wait() async -> UInt64 {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            isReady = true
            readyContinuation?.resume()
            readyContinuation = nil
        }
    }

    func waitUntilReady() async {
        guard !isReady else { return }
        await withCheckedContinuation { readyContinuation = $0 }
    }

    func complete(_ token: UInt64) {
        continuation?.resume(returning: token)
        continuation = nil
    }
}
final class VoiceTurnCoreTests: XCTestCase {
    func testLegalTurnLifecycle() {
        var machine = VoiceTurnStateMachine()
        XCTAssertTrue(machine.transition(to: .listening))
        XCTAssertTrue(machine.transition(to: .thinking))
        XCTAssertTrue(machine.transition(to: .speaking))
        XCTAssertTrue(machine.transition(to: .idle))
        XCTAssertEqual(machine.phase, .idle)
    }

    func testPipelinedSpeechMayReturnToThinkingBetweenChunks() {
        var machine = VoiceTurnStateMachine()
        XCTAssertTrue(machine.transition(to: .thinking))
        XCTAssertTrue(machine.transition(to: .speaking))
        XCTAssertTrue(machine.transition(to: .thinking))
        XCTAssertTrue(machine.transition(to: .speaking))
        XCTAssertTrue(machine.transition(to: .idle))
    }

    func testRejectsIllegalTransitions() {
        var machine = VoiceTurnStateMachine()
        XCTAssertFalse(machine.transition(to: .speaking))
        XCTAssertEqual(machine.phase, .idle)
        XCTAssertTrue(machine.transition(to: .thinking))
        XCTAssertFalse(machine.transition(to: .listening))
        XCTAssertEqual(machine.phase, .thinking)
    }

    func testInterruptFromEveryActiveStageInvalidatesTheTurn() {
        for active in [VoiceTurnPhase.listening, .thinking, .speaking] {
            var machine = VoiceTurnStateMachine()
            var gate = TurnGenerationGate()
            let oldTurn = gate.begin()
            XCTAssertTrue(machine.transition(to: .listening))
            if active == .thinking || active == .speaking {
                XCTAssertTrue(machine.transition(to: .thinking))
            }
            if active == .speaking {
                XCTAssertTrue(machine.transition(to: .speaking))
            }
            XCTAssertEqual(machine.phase, active)
            XCTAssertTrue(machine.transition(to: .interrupted))
            gate.invalidate()
            XCTAssertFalse(gate.accepts(oldTurn), "stale response accepted after interrupt from \(active)")
        }
    }

    func testTapInterruptFromIdleLeavesAStableRestState() {
        var machine = VoiceTurnStateMachine()
        XCTAssertTrue(machine.transition(to: .interrupted))
        XCTAssertTrue(machine.transition(to: .idle))
    }

    func testCancelledThenLateOldResponseCannotPassGenerationGuard() async {
        var gate = TurnGenerationGate()
        let old = gate.begin()
        let response = DelayedVoiceResponse()
        let work = Task { await response.wait() }
        await response.waitUntilReady() // The simulated network call is now suspended.
        gate.invalidate()
        let new = gate.begin()
        await response.complete(old) // The old response arrives after the new turn began.
        let lateToken = await work.value
        XCTAssertFalse(gate.accepts(lateToken), "a cancelled network result must not reach playback")
        XCTAssertTrue(gate.accepts(new))
    }

    func testLatencyLedgerUsesMonotonicMillisecondsWithoutPayloadData() {
        var ledger = VoiceLatencyLedger()
        ledger.begin(at: 10)
        XCTAssertEqual(ledger.mark(.micStarted, at: 10.2)!, 200, accuracy: 0.001)
        XCTAssertEqual(ledger.mark(.sttFinal, at: 12.1)!, 2_100, accuracy: 0.001)
        XCTAssertEqual(ledger.elapsedMs(for: .sttFinal)!, 2_100, accuracy: 0.001)
        XCTAssertFalse(ledger.exceededTarget(.sttFinal))
    }

    func testLatencyTargetsAreDefinedForAllStages() {
        XCTAssertEqual(VoiceLatencyStage.allCases.count, 8)
        XCTAssertTrue(VoiceLatencyStage.allCases.allSatisfy { $0.targetMs > 0 })
    }

    func testLatencyBudgetOverrunIsReportedDeterministically() {
        var ledger = VoiceLatencyLedger()
        ledger.begin(at: 100)
        _ = ledger.mark(.micStarted, at: 100.2)
        _ = ledger.mark(.sttFinal, at: 105)
        XCTAssertFalse(ledger.exceededTarget(.micStarted))
        XCTAssertTrue(ledger.exceededTarget(.sttFinal))
    }

    func testEveryNetworkStageHasABoundedDeadline() {
        XCTAssertEqual(VoiceStageDeadline.allCases.count, 6)
        XCTAssertEqual(VoiceStageDeadline.firstVideo.seconds, 2)
        XCTAssertEqual(VoiceStageDeadline.firstAudio.seconds, 12)
        XCTAssertEqual(VoiceStageDeadline.sttFinal.seconds, 20)
        XCTAssertEqual(VoiceStageDeadline.gatewayReply.seconds, 45)
        XCTAssertTrue(VoiceStageDeadline.allCases.allSatisfy { $0.seconds.isFinite && $0.seconds > 0 })
    }

    func testVideoQueueMemoryAndClipCountBudgetIsBounded() {
        XCTAssertTrue(AvatarVideoBudget.canQueue(clipCount: 0, queuedBytes: 0, newClipBytes: 1024))
        XCTAssertTrue(AvatarVideoBudget.canQueue(clipCount: 2, queuedBytes: 10 * 1024 * 1024, newClipBytes: 1 * 1024 * 1024))
        XCTAssertFalse(AvatarVideoBudget.canQueue(clipCount: 3, queuedBytes: 0, newClipBytes: 1))
        XCTAssertFalse(AvatarVideoBudget.canQueue(clipCount: 1, queuedBytes: 24 * 1024 * 1024, newClipBytes: 1))
        XCTAssertFalse(AvatarVideoBudget.canQueue(clipCount: 0, queuedBytes: 0, newClipBytes: 24 * 1024 * 1024 + 1))
    }

    func testGatewayModerationDispositionWithholdsUnknownAndNonAllowedStates() {
        XCTAssertFalse(GatewaySafetyDispositionPolicy.shouldWithhold(nil))
        XCTAssertFalse(GatewaySafetyDispositionPolicy.shouldWithhold("allowed"))
        XCTAssertFalse(GatewaySafetyDispositionPolicy.shouldWithhold(" ALLOWED "))
        XCTAssertTrue(GatewaySafetyDispositionPolicy.shouldWithhold("blocked"))
        XCTAssertTrue(GatewaySafetyDispositionPolicy.shouldWithhold("review"))
        XCTAssertTrue(GatewaySafetyDispositionPolicy.shouldWithhold("unknown"))
    }

    func testVideoFailureAndReduceMotionAlwaysChooseCanonicalPortrait() {
        XCTAssertEqual(AvatarFallbackPolicy.surface(videoAvailable: false, reduceMotion: false, playbackFailed: true), .canonicalPortrait)
        XCTAssertEqual(AvatarFallbackPolicy.surface(videoAvailable: true, reduceMotion: true, playbackFailed: false), .canonicalPortrait)
        XCTAssertEqual(AvatarFallbackPolicy.surface(videoAvailable: false, reduceMotion: false, playbackFailed: false), .idleLoop)
        XCTAssertEqual(AvatarFallbackPolicy.surface(videoAvailable: true, reduceMotion: false, playbackFailed: false), .speechVideo)
        XCTAssertEqual(AvatarFallbackPolicy.surface(videoAvailable: true, reduceMotion: false, playbackFailed: false, lowPowerMode: true), .canonicalPortrait)
        XCTAssertEqual(AvatarFallbackPolicy.surface(videoAvailable: true, reduceMotion: false, playbackFailed: false, thermalCritical: true), .canonicalPortrait)
    }
    func testAudioDelegateCompletionGuardsRejectStaleCallbacksAndInterruptedTurns() {
        let completedRecorder = NSObject()
        let replacementRecorder = NSObject()
        let completedPlayer = NSObject()
        let replacementPlayer = NSObject()
        let recorderID = ObjectIdentifier(completedRecorder)
        let replacementRecorderID = ObjectIdentifier(replacementRecorder)
        let playerID = ObjectIdentifier(completedPlayer)
        let replacementPlayerID = ObjectIdentifier(replacementPlayer)

        XCTAssertTrue(AudioDelegateCompletionGuard.shouldHandleRecorder(
            completedRecorderID: recorderID,
            currentRecorderID: recorderID,
            isRecording: true
        ))
        XCTAssertFalse(AudioDelegateCompletionGuard.shouldHandleRecorder(
            completedRecorderID: recorderID,
            currentRecorderID: replacementRecorderID,
            isRecording: true
        ))
        XCTAssertFalse(AudioDelegateCompletionGuard.shouldHandleRecorder(
            completedRecorderID: recorderID,
            currentRecorderID: recorderID,
            isRecording: false
        ))

        XCTAssertTrue(AudioDelegateCompletionGuard.shouldHandlePlayer(
            completedPlayerID: playerID,
            currentPlayerID: playerID,
            completionOperationID: 42,
            currentOperationID: 42
        ))
        XCTAssertFalse(AudioDelegateCompletionGuard.shouldHandlePlayer(
            completedPlayerID: playerID,
            currentPlayerID: replacementPlayerID,
            completionOperationID: 42,
            currentOperationID: 42
        ))
        XCTAssertFalse(AudioDelegateCompletionGuard.shouldHandlePlayer(
            completedPlayerID: playerID,
            currentPlayerID: playerID,
            completionOperationID: 41,
            currentOperationID: 42
        ))
        XCTAssertFalse(AudioDelegateCompletionGuard.shouldHandlePlayer(
            completedPlayerID: playerID,
            currentPlayerID: playerID,
            completionOperationID: nil,
            currentOperationID: 42
        ))
    }

}
