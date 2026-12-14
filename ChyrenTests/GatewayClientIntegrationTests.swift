import XCTest
import Foundation
@testable import Chyren

private struct StubHTTPResponse {
    let status: Int
    let body: Data
    let headers: [String: String]
}

private final class StubHTTPState: @unchecked Sendable {
    let lock = NSLock()
    var handler: ((URLRequest) throws -> StubHTTPResponse)?
    func set(_ value: ((URLRequest) throws -> StubHTTPResponse)?) {
        lock.lock(); defer { lock.unlock() }
        handler = value
    }
    func get() -> ((URLRequest) throws -> StubHTTPResponse)? {
        lock.lock(); defer { lock.unlock() }
        return handler
    }
}

private final class MockGatewayURLProtocol: URLProtocol {
    static let state = StubHTTPState()
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let handler = Self.state.get() else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        do {
            let stub = try handler(request)
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: stub.status,
                httpVersion: "HTTP/1.1",
                headerFields: stub.headers
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: stub.body)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }
    override func stopLoading() {}
}

@MainActor
final class GatewayClientIntegrationTests: XCTestCase {
    private var revokeCount = 0

    private func client() -> GatewayClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockGatewayURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let gateway = GatewayClient(
            session: session,
            tokenProvider: { "ci-test-bearer-token" },
            tokenRevoker: { self.revokeCount += 1 }
        )
        gateway.baseURLString = "https://gateway.test.invalid"
        return gateway
    }

    private func respond(status: Int = 200, json: String) {
        MockGatewayURLProtocol.state.set { _ in
            StubHTTPResponse(status: status, body: Data(json.utf8), headers: ["Content-Type": "application/json"])
        }
    }

    func testMockGatewayChatSuccessDecodesAllowedSafetyMetadata() async throws {
        respond(json: #"{"answer":"Hello from the mock gateway","threadId":"thread-1","status":"done","safety":{"disposition":"allowed","reason":null}}"#)
        let reply = try await client().chat("hello", threadId: "thread-1")
        XCTAssertEqual(reply.spokenText, "Hello from the mock gateway")
        XCTAssertFalse(reply.shouldWithholdForSafety)
    }

    func testSafetyWithheldResponseIsMarkedForWithholding() async throws {
        respond(json: #"{"answer":"not for delivery","threadId":"thread-2","safety":{"disposition":"blocked","reason":"policy-test"}}"#)
        let reply = try await client().chat("unsafe", threadId: "thread-2")
        XCTAssertTrue(reply.shouldWithholdForSafety)
        XCTAssertEqual(reply.safety?.reason, "policy-test")
    }

    func testGatewayTimeoutPropagates() async {
        MockGatewayURLProtocol.state.set { _ in throw URLError(.timedOut) }
        do {
            _ = try await client().chat("timeout", threadId: "timeout")
            XCTFail("Expected a timeout.")
        } catch let error as URLError {
            XCTAssertEqual(error.code, .timedOut)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testMalformedChatJSONIsRejected() async {
        respond(json: "{not-json")
        do {
            _ = try await client().chat("malformed", threadId: "malformed")
            XCTFail("Expected malformed JSON to fail decoding.")
        } catch is DecodingError {
            XCTAssertTrue(true)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testUnauthorized401InvokesTokenRevocation() async {
        revokeCount = 0
        respond(status: 401, json: #"{"error":"expired token"}"#)
        do {
            _ = try await client().chat("unauthorized", threadId: "401")
            XCTFail("Expected 401.")
        } catch let error as GatewayClientError {
            if case .unauthorized = error { XCTAssertEqual(revokeCount, 1) }
            else { XCTFail("Unexpected gateway error: \(error)") }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testRateLimit429Propagates() async {
        respond(status: 429, json: #"{"error":"slow down"}"#)
        do {
            _ = try await client().chat("rate limited", threadId: "429")
            XCTFail("Expected HTTP 429.")
        } catch let error as GatewayClientError {
            if case .http(let status, _) = error { XCTAssertEqual(status, 429) }
            else { XCTFail("Unexpected gateway error: \(error)") }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testServer5xxPropagates() async {
        respond(status: 503, json: #"{"error":"upstream unavailable"}"#)
        do {
            _ = try await client().chat("server failure", threadId: "503")
            XCTFail("Expected HTTP 503.")
        } catch let error as GatewayClientError {
            if case .http(let status, _) = error { XCTAssertEqual(status, 503) }
            else { XCTFail("Unexpected gateway error: \(error)") }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testMalformedSpeechCuesAreRejected() async {
        respond(json: #"{"text":"bad cues","audioBase64":"AQID","audioMimeType":"audio/wav","videoBase64":"AQID","videoMimeType":"video/mp4","durationMs":100,"spans":[{"startMs":0,"endMs":80,"mouth":"not-supported","phoneme":"x","word":"bad"}],"engine":"kokoro","model":"kokoro-v1.0 (onnx, int8)","voice":"af_heart"}"#)
        do {
            _ = try await client().speakVideo("bad cues", voice: "af_heart")
            XCTFail("Expected invalid mouth cues.")
        } catch let error as SpeechCueValidationError {
            XCTAssertEqual(error, .unsupportedMouth(index: 0, mouth: "not-supported"))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testValidSpeechVideoResponsePassesCueAndIdentityValidation() async throws {
        respond(json: #"{"text":"hello","audioBase64":"AQID","audioMimeType":"audio/wav","videoBase64":"AQID","videoMimeType":"video/mp4","durationMs":100,"spans":[{"startMs":0,"endMs":80,"mouth":"ah","phoneme":"a","word":"hello"}],"engine":"kokoro","model":"kokoro-v1.0 (onnx, int8)","voice":"af_heart"}"#)
        let clip = try await client().speakVideo("hello", voice: "af_heart")
        XCTAssertEqual(clip.voice, "af_heart")
        XCTAssertEqual(clip.spans?.count, 1)
    }

    func testUnattestedSpeechIdentityIsRejected() async {
        respond(json: #"{"text":"hello","audioBase64":"AQID","audioMimeType":"audio/wav","videoBase64":"AQID","videoMimeType":"video/mp4","durationMs":100,"spans":[],"engine":"other","model":"other","voice":"af_heart"}"#)
        do {
            _ = try await client().speakVideo("hello", voice: "af_heart")
            XCTFail("Expected engine attestation failure.")
        } catch let error as GatewayClientError {
            if case .unverifiedSpeechVoice = error { XCTAssertTrue(true) }
            else { XCTFail("Unexpected gateway error: \(error)") }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testGatewayRejectsMissingAuthorizationBeforeNetwork() async {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockGatewayURLProtocol.self]
        let gateway = GatewayClient(session: URLSession(configuration: configuration), tokenProvider: { nil }, tokenRevoker: {})
        gateway.baseURLString = "https://gateway.test.invalid"
        do {
            _ = try await gateway.chat("no token", threadId: "no-token")
            XCTFail("Expected missing token to fail before network.")
        } catch let error as GatewayClientError {
            if case .unpaired = error { XCTAssertTrue(true) }
            else { XCTFail("Unexpected gateway error: \(error)") }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }
}
