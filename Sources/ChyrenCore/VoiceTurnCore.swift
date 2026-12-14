import Foundation

public enum VoiceTurnPhase: String, CaseIterable, Sendable { case idle, listening, thinking, speaking, interrupted, error }

public struct VoiceTurnStateMachine: Sendable {
    public private(set) var phase: VoiceTurnPhase = .idle
    public init() {}

    @discardableResult
    public mutating func transition(to next: VoiceTurnPhase) -> Bool {
        if next == phase { return true }
        let allowed: Set<VoiceTurnPhase>
        switch phase {
        case .idle: allowed = [.listening, .thinking, .interrupted, .error]
        case .listening: allowed = [.thinking, .interrupted, .error]
        case .thinking: allowed = [.speaking, .idle, .interrupted, .error]
        // Speech may temporarily return to synthesis between pipelined clips.
        case .speaking: allowed = [.speaking, .thinking, .idle, .interrupted, .error]
        case .interrupted: allowed = [.idle, .listening, .thinking, .error]
        case .error: allowed = [.idle, .listening, .thinking, .interrupted]
        }
        guard allowed.contains(next) else { return false }
        phase = next
        return true
    }
}

/// A new token is issued for every turn; invalidate it before cancelling async work.
public struct TurnGenerationGate: Sendable {
    public private(set) var current: UInt64 = 0
    public init() {}
    public mutating func begin() -> UInt64 { current &+= 1; return current }
    @discardableResult public mutating func invalidate() -> UInt64 { current &+= 1; return current }
    public func accepts(_ token: UInt64) -> Bool { token == current }
}

public enum VoiceLatencyStage: String, CaseIterable, Sendable {
    case micStarted, sttPartial, sttFinal, gatewayFirstToken, gatewayReply, firstAudioChunk, avatarFirstFrame, audibleStart
    public var targetMs: Double {
        switch self {
        case .micStarted: return 500
        case .sttPartial: return 1_000
        case .sttFinal: return 3_500
        case .gatewayFirstToken: return 1_500
        case .gatewayReply: return 8_000
        case .firstAudioChunk: return 4_500
        case .avatarFirstFrame: return 1_000
        case .audibleStart: return 500
        }
    }
}

/// Monotonic stage marks only. No transcript, audio, host or request payload is stored.
public struct VoiceLatencyLedger: Sendable {
    private var startedAt: Double?
    private var marks: [VoiceLatencyStage: Double] = [:]
    public init() {}
    public mutating func begin(at monotonicSeconds: Double) { startedAt = monotonicSeconds; marks.removeAll(keepingCapacity: true) }
    @discardableResult public mutating func mark(_ stage: VoiceLatencyStage, at monotonicSeconds: Double) -> Double? {
        guard let startedAt, monotonicSeconds.isFinite, monotonicSeconds >= startedAt else { return nil }
        let elapsed = (monotonicSeconds - startedAt) * 1_000
        marks[stage] = elapsed
        return elapsed
    }
    public func elapsedMs(for stage: VoiceLatencyStage) -> Double? { marks[stage] }
    public func exceededTarget(_ stage: VoiceLatencyStage) -> Bool {
        guard let elapsed = marks[stage] else { return false }
        return elapsed > stage.targetMs
    }
}


public enum VoiceStageDeadline: String, CaseIterable, Sendable {
    case sttFinal, gatewayReply, firstVideo, firstAudio, videoChunk, audioChunk

    public var seconds: Double {
        switch self {
        case .sttFinal: return 20
        case .gatewayReply: return 45
        case .firstVideo: return 2
        case .firstAudio: return 12
        case .videoChunk: return 25
        case .audioChunk: return 15
        }
    }
}

public enum AvatarVideoBudget {
    public static let maximumQueuedClips = 3
    public static let maximumQueuedBytes = 24 * 1024 * 1024

    public static func canQueue(clipCount: Int, queuedBytes: Int, newClipBytes: Int) -> Bool {
        guard clipCount >= 0, queuedBytes >= 0, newClipBytes > 0 else { return false }
        guard clipCount < maximumQueuedClips, queuedBytes <= maximumQueuedBytes else { return false }
        return newClipBytes <= maximumQueuedBytes - queuedBytes
    }
}
public enum GatewaySafetyDispositionPolicy {
    /// Explicitly non-allowed or unknown gateway states are withheld.
    /// A missing value does not prove filtering occurred; it is a gateway contract gap.
    public static func shouldWithhold(_ disposition: String?) -> Bool {
        guard let value = disposition?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !value.isEmpty else { return false }
        return value != "allowed"
    }
}

public enum AvatarFallbackPolicy {
    public enum Surface: Equatable, Sendable { case idleLoop, canonicalPortrait, speechVideo }

    public static func surface(
        videoAvailable: Bool,
        reduceMotion: Bool,
        playbackFailed: Bool,
        lowPowerMode: Bool = false,
        thermalCritical: Bool = false
    ) -> Surface {
        if playbackFailed || reduceMotion || lowPowerMode || thermalCritical {
            return .canonicalPortrait
        }
        return videoAvailable ? .speechVideo : .idleLoop
    }
}


/// Value-only guards for AVFoundation delegate callbacks delivered across actor isolation.
public enum AudioDelegateCompletionGuard {
    public static func shouldHandleRecorder(
        completedRecorderID: ObjectIdentifier,
        currentRecorderID: ObjectIdentifier?,
        isRecording: Bool
    ) -> Bool {
        isRecording && completedRecorderID == currentRecorderID
    }

    public static func shouldHandlePlayer(
        completedPlayerID: ObjectIdentifier,
        currentPlayerID: ObjectIdentifier?,
        completionOperationID: UInt64?,
        currentOperationID: UInt64
    ) -> Bool {
        completedPlayerID == currentPlayerID && completionOperationID == currentOperationID
    }
}
