import Foundation

struct PairGrant: Decodable {
    let deviceId: String
    let label: String
    let token: String
}

struct DeviceIdentity: Decodable {
    let deviceId: String
    let label: String
}

struct GatewayHealth: Decodable {
    let ok: Bool
}

struct ChatSafetyMetadata: Decodable, Sendable {
    let disposition: String?
    let reason: String?
}

struct ChatReply: Decodable, Sendable {
    let answer: String?
    let response: String?
    let threadId: String?
    let status: String?
    let ticket: TicketInfo?
    let safety: ChatSafetyMetadata?

    init(
        answer: String?,
        response: String?,
        threadId: String?,
        status: String?,
        ticket: TicketInfo?,
        safety: ChatSafetyMetadata? = nil
    ) {
        self.answer = answer
        self.response = response
        self.threadId = threadId
        self.status = status
        self.ticket = ticket
        self.safety = safety
    }

    private enum CodingKeys: String, CodingKey {
        case answer, response, threadId, status, ticket, safety
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        answer = try values.decodeIfPresent(String.self, forKey: .answer)
        response = try values.decodeIfPresent(String.self, forKey: .response)
        threadId = try values.decodeIfPresent(String.self, forKey: .threadId)
        status = try values.decodeIfPresent(String.self, forKey: .status)
        ticket = try values.decodeIfPresent(TicketInfo.self, forKey: .ticket)
        safety = try values.decodeIfPresent(ChatSafetyMetadata.self, forKey: .safety)
    }

    /// The client fails closed for explicit gateway moderation states other than "allowed".
    /// Absence of this metadata is a backend integration gap, not proof that filtering occurred.
    var shouldWithholdForSafety: Bool {
        GatewaySafetyDispositionPolicy.shouldWithhold(safety?.disposition)
    }

    var spokenText: String {
        let primary = (answer ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return primary.isEmpty ? (response ?? "").trimmingCharacters(in: .whitespacesAndNewlines) : primary
    }
}

struct TicketInfo: Decodable, Sendable {
    let id: String?
    let state: String?
    let reason: String?
}

private struct TicketEnvelope: Decodable {
    let ticket: TicketInfo
    let result: TicketResult?
}
private struct TicketResult: Decodable {
    let text: String?
}
private struct TranscriptionReply: Decodable { let text: String }
struct SpeechClip: Decodable, Sendable {
    let text: String
    let audioBase64: String
    let sampleRate: Int
    let durationMs: Double
    let spans: [SpeechSpan]
    let engine: String?
    let model: String?
    let voice: String?
}

struct SpeechVideoClip: Decodable, Sendable {
    let text: String
    let audioBase64: String
    let audioMimeType: String?
    let videoBase64: String
    let videoMimeType: String
    let durationMs: Double
    let spans: [SpeechSpan]?
    let engine: String?
    let model: String?
    let voice: String?
}
private struct GatewayFailure: Decodable { let error: String? }

enum GatewayClientError: LocalizedError {
    case invalidURL
    case unpaired
    case unauthorized
    case http(Int, String)
    case emptyAnswer
    case invalidAudio
    case invalidPairingCode
    case audioTooLarge
    case textTooLong
    case invalidSpeechVideo
    case unverifiedSpeechVoice
    case stageTimeout(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Enter a valid HTTPS Chyren gateway URL. Insecure HTTP gateways are not supported."
        case .unpaired: return "This device is not paired. Enter a one-time pairing code in Settings."
        case .unauthorized: return "The gateway rejected this device token. Pair this device again."
        case .http(let code, let message): return "Gateway error (HTTP \(code)): \(message)"
        case .emptyAnswer: return "The gateway returned no answer."
        case .invalidAudio: return "The speech service returned an invalid audio buffer."
        case .invalidPairingCode: return "Pairing codes must be between 6 and 20 characters."
        case .audioTooLarge: return "That recording is too large to send. Keep voice turns under 90 seconds."
        case .textTooLong: return "The speech service accepts at most 1,200 UTF-16 characters per request."
        case .invalidSpeechVideo: return "The speech service returned an invalid or empty MP4."
        case .unverifiedSpeechVoice: return "The gateway did not attest Kokoro af_heart. Lip-sync video was not played."
        case .stageTimeout(let stage): return "The \(stage) stage timed out. You can retry or use typed chat."
        }
    }
}

/// Narrow gateway boundary so the app model can be exercised with deterministic test services.
protocol GatewayServicing: AnyObject {
    var baseURLString: String { get set }
    var isPaired: Bool { get }
    func pair(code: String) async throws
    func forgetDevice() -> Bool
    func health() async throws -> GatewayHealth
    func identity() async throws -> DeviceIdentity
    func chat(_ message: String, threadId: String) async throws -> ChatReply
    func transcribe(audio: Data, mimeType: String) async throws -> String
    func speak(_ text: String) async throws -> SpeechClip
    func speakVideo(_ text: String, voice: String) async throws -> SpeechVideoClip
}

extension GatewayServicing {
    func transcribe(audio: Data) async throws -> String {
        try await transcribe(audio: audio, mimeType: "audio/mp4")
    }
}

/// Client for the existing Chyren mobile gateway. No provider keys are stored in this app.
final class GatewayClient: GatewayServicing {
    // Publisher supplies a public HTTPS endpoint at runtime; no private-network or
    // developer/Tailscale host is shipped as a default.
    static let defaultURL = ""
    private let urlKey = "chyren.gateway.url"
    private let session: URLSession
    private let tokenProvider: () -> String?
    private let tokenRevoker: () -> Void

    init(
        session: URLSession? = nil,
        tokenProvider: (() -> String?)? = nil,
        tokenRevoker: (() -> Void)? = nil
    ) {
        self.tokenProvider = tokenProvider ?? { SecureTokenStore.read() }
        self.tokenRevoker = tokenRevoker ?? { _ = SecureTokenStore.delete() }
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.urlCache = nil
            configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
            configuration.httpCookieStorage = nil
            configuration.urlCredentialStorage = nil
            self.session = URLSession(configuration: configuration)
        }
    }

    var baseURLString: String {
        get { ProtectedLocalStore.shared.loadString(forKey: urlKey) ?? Self.defaultURL }
        set {
            let clean = newValue.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            try? ProtectedLocalStore.shared.saveString(clean, forKey: urlKey)
        }
    }

    var isPaired: Bool { SecureTokenStore.read()?.isEmpty == false }

    func pair(code: String) async throws {
        let cleanCode = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (6...20).contains(cleanCode.count) else { throw GatewayClientError.invalidPairingCode }
        let grant: PairGrant = try await request(
            path: "/pair/claim",
            method: "POST",
            body: ["code": cleanCode],
            authenticated: false,
            timeout: 15
        )
        try SecureTokenStore.save(grant.token)
    }

    func forgetDevice() -> Bool { SecureTokenStore.delete() }

    func health() async throws -> GatewayHealth {
        try await request(path: "/health", method: "GET", authenticated: false, timeout: 8)
    }

    func identity() async throws -> DeviceIdentity {
        try await request(path: "/me", method: "GET", timeout: 8)
    }

    func chat(_ message: String, threadId: String) async throws -> ChatReply {
        var reply: ChatReply = try await request(
            path: "/api/chat",
            method: "POST",
            body: ["message": message, "threadId": threadId, "sources": 4, "style": "voice"],
            timeout: 120
        )
        if reply.status == "pending", let ticketId = reply.ticket?.id {
            for _ in 0..<45 {
                try Task.checkCancellation()
                try await Task.sleep(for: .seconds(2))
                let envelope: TicketEnvelope = try await request(
                    path: "/tickets/\(ticketId)",
                    method: "GET",
                    timeout: 15
                )
                if envelope.ticket.state == "done", let text = envelope.result?.text, !text.isEmpty {
                    reply = ChatReply(answer: text, response: text, threadId: reply.threadId, status: "done", ticket: envelope.ticket)
                    return reply
                }
                if envelope.ticket.state == "failed" {
                    throw GatewayClientError.http(502, envelope.ticket.reason ?? "The turn failed.")
                }
            }
            throw GatewayClientError.http(504, "The answer did not arrive in time.")
        }
        guard !reply.spokenText.isEmpty else { throw GatewayClientError.emptyAnswer }
        return reply
    }

    func transcribe(audio: Data, mimeType: String = "audio/mp4") async throws -> String {
        guard audio.count <= 12 * 1024 * 1024 else { throw GatewayClientError.audioTooLarge }
        let payload: TranscriptionReply = try await request(
            path: "/speech/transcribe",
            method: "POST",
            body: ["audioBase64": audio.base64EncodedString(), "mimeType": mimeType],
            timeout: 90
        )
        let text = payload.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw GatewayClientError.emptyAnswer }
        return text
    }

    func speak(_ text: String) async throws -> SpeechClip {
        guard text.utf16.count <= 1_200 else { throw GatewayClientError.textTooLong }
        let clip: SpeechClip
        do {
            clip = try await request(
                path: "/speech/speak",
                method: "POST",
                body: ["text": text, "voice": "af_heart"],
                timeout: 15
            )
        } catch GatewayClientError.http(400, _) {
            // Older strict gateways accept only {text}; they remain audio-compatible,
            // but without response metadata the client does not claim voice attestation.
            clip = try await request(
                path: "/speech/speak",
                method: "POST",
                body: ["text": text],
                timeout: 15
            )
        }
        if let voice = clip.voice, voice != "af_heart" { throw GatewayClientError.unverifiedSpeechVoice }
        if let engine = clip.engine, engine != "kokoro" { throw GatewayClientError.unverifiedSpeechVoice }
        if let model = clip.model, model != "kokoro-v1.0 (onnx, int8)" { throw GatewayClientError.unverifiedSpeechVoice }
        guard Data(base64Encoded: clip.audioBase64) != nil else { throw GatewayClientError.invalidAudio }
        return clip
    }

    func speakVideo(_ text: String, voice: String = "af_heart") async throws -> SpeechVideoClip {
        guard text.utf16.count <= 600 else { throw GatewayClientError.textTooLong }
        let clip: SpeechVideoClip = try await request(
            path: "/speech/speak_video",
            method: "POST",
            body: ["text": text, "voice": voice],
            timeout: 30
        )
        guard voice == "af_heart", clip.engine == "kokoro",
              clip.model == "kokoro-v1.0 (onnx, int8)", clip.voice == voice else {
            throw GatewayClientError.unverifiedSpeechVoice
        }
        // 24 MiB decoded MP4 cap; reject oversized base64 before allocating the video buffer.
        guard clip.videoBase64.utf8.count <= 32 * 1024 * 1024,
              clip.videoMimeType.lowercased() == "video/mp4",
              let data = Data(base64Encoded: clip.videoBase64), !data.isEmpty,
              data.count <= 24 * 1024 * 1024,
              let audio = Data(base64Encoded: clip.audioBase64), !audio.isEmpty,
              clip.durationMs.isFinite, clip.durationMs > 0 else {
            throw GatewayClientError.invalidSpeechVideo
        }
        if let spans = clip.spans { _ = try PhonemeTimeline.validate(spans, durationMs: clip.durationMs) }
        return clip
    }

    private func request<T: Decodable>(
        path: String,
        method: String,
        body: [String: Any]? = nil,
        authenticated: Bool = true,
        timeout: TimeInterval
    ) async throws -> T {
        guard var components = URLComponents(string: baseURLString),
              components.scheme?.lowercased() == "https",
              let host = components.host?.lowercased(),
              !host.isEmpty,
              components.user == nil,
              components.password == nil,
              components.query == nil,
              components.fragment == nil else {
            throw GatewayClientError.invalidURL
        }
        components.path = path
        guard let url = components.url else { throw GatewayClientError.invalidURL }

        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpMethod = method
        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if authenticated {
            guard let token = tokenProvider(), !token.isEmpty else { throw GatewayClientError.unpaired }
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw GatewayClientError.http(0, "No HTTP response.") }
        guard (200..<300).contains(http.statusCode) else {
            if http.statusCode == 401 {
                tokenRevoker()
                throw GatewayClientError.unauthorized
            }
            let failure = try? JSONDecoder().decode(GatewayFailure.self, from: data)
            throw GatewayClientError.http(http.statusCode, failure?.error ?? "Request failed.")
        }
        return try JSONDecoder().decode(T.self, from: data)
    }
}
