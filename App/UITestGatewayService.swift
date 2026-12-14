#if CHYREN_UI_TESTING
import Foundation

/// Deterministic in-process gateway compiled only into the Debug UI-test build.
final class UITestGatewayService: GatewayServicing {
    var baseURLString = "https://ui-test.invalid"
    var isPaired: Bool { true }

    func pair(code: String) async throws {}
    func forgetDevice() -> Bool { true }
    func health() async throws -> GatewayHealth { GatewayHealth(ok: true) }
    func identity() async throws -> DeviceIdentity {
        DeviceIdentity(deviceId: "ui-test-device", label: "UI Test Gateway")
    }
    func chat(_ message: String, threadId: String) async throws -> ChatReply {
        ChatReply(
            answer: "Mocked Chyren reply.",
            response: nil,
            threadId: threadId,
            status: "done",
            ticket: nil,
            safety: ChatSafetyMetadata(disposition: "allowed", reason: nil)
        )
    }
    func transcribe(audio: Data, mimeType: String) async throws -> String { "Mocked voice transcript." }
    func speak(_ text: String) async throws -> SpeechClip {
        throw GatewayClientError.stageTimeout("speech disabled in deterministic UI tests")
    }
    func speakVideo(_ text: String, voice: String) async throws -> SpeechVideoClip {
        throw GatewayClientError.stageTimeout("video disabled in deterministic UI tests")
    }
}
#endif
