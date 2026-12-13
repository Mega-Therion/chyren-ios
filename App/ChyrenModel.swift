import Foundation
import AVFoundation
import Combine

enum AppSheet: String, Identifiable, Equatable {
    case memory, crew, portal, settings, typed
    var id: String { rawValue }
}

private struct SpeechAudioSegment {
    let data: Data
    let spans: [SpeechSpan]
    let durationMs: Int
}

@MainActor
final class ChyrenModel: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var state: AvatarState
    @Published var isRecording = false
    @Published var gatewayConnected = false
    @Published var gatewayLabel = "Not paired"
    @Published var activeSheet: AppSheet?
    @Published var captionText = "Your private channel is ready when you are."
    @Published var lastUserText = ""
    @Published var lastAssistantText = ""
    @Published var errorMessage: String?
    @Published var spans: [SpeechSpan] = []
    @Published var activeSpanIndex: Int?
    @Published var isPairing = false

    let gateway = GatewayClient()
    let conversations = ConversationStore()

    private var recorder: AVAudioRecorder?
    private var recordingURL: URL?
    private var player: AVAudioPlayer?
    private var playbackTimer: Timer?
    private var speechQueue: [SpeechAudioSegment] = []
    private var currentSpeechSegment = 0
    private var playbackOffsetMs = 0.0

    private var turnTask: Task<Void, Never>?
    private var pushToTalkHeld = false

    var activeConversationID: String { conversations.activeConversationID }
    var activeSpan: SpeechSpan? {
        guard let index = activeSpanIndex, spans.indices.contains(index) else { return nil }
        return spans[index]
    }
    var isBusy: Bool { state == .thinking || state == .speaking }
    var stateLabel: String {
        switch state {
        case .listening: return "LISTENING"
        case .thinking: return "THINKING"
        case .speaking: return "SPEAKING"
        case .paused: return "PAUSED"
        case .offline: return "OFFLINE"
        }
    }

    override init() {
        state = .paused
        super.init()
        if !gateway.isPaired { state = .offline }
    }

    func refreshConnection() async {
        do {
            let health = try await gateway.health()
            guard health.ok else { throw GatewayClientError.http(503, "Gateway health check failed.") }
            let identity = try await gateway.identity()
            gatewayConnected = true
            gatewayLabel = identity.label
            if state == .offline { state = .paused }
        } catch {
            gatewayConnected = false
            gatewayLabel = gateway.isPaired ? "Gateway unreachable" : "Not paired"
            if state != .listening && state != .speaking && state != .thinking { state = .offline }
        }
    }

    func updateGatewayURL(_ value: String) { gateway.baseURLString = value }

    func pair(code: String) async {
        isPairing = true
        defer { isPairing = false }
        do {
            try await gateway.pair(code: code)
            await refreshConnection()
            if gatewayConnected {
                errorMessage = nil
                state = .paused
            }
        } catch {
            errorMessage = error.localizedDescription
            state = .offline
        }
    }

    func forgetDevice() {
        interrupt()
        gateway.forgetDevice()
        gatewayConnected = false
        gatewayLabel = "Not paired"
        state = .offline
    }

    func beginPushToTalk() {
        guard !isRecording, !isBusy else { return }
        pushToTalkHeld = true
        guard gatewayConnected, gateway.isPaired else {
            errorMessage = "Pair this device with the Chyren gateway in Settings before speaking."
            pushToTalkHeld = false
            state = .offline
            return
        }
        errorMessage = nil
        Task {
            let granted = await requestMicrophonePermission()
            guard self.pushToTalkHeld else { return }
            guard granted else {
                self.pushToTalkHeld = false
                errorMessage = "Microphone access is off. Allow it in Settings to speak to Chyren."
                state = .paused
                return
            }
            do {
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetooth])
                try session.setActive(true)
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("chyren-input-\(UUID().uuidString).m4a")
                let settings: [String: Any] = [
                    AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                    AVSampleRateKey: 16_000,
                    AVNumberOfChannelsKey: 1,
                    AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue
                ]
                let newRecorder = try AVAudioRecorder(url: url, settings: settings)
                newRecorder.prepareToRecord()
                guard newRecorder.record() else { throw GatewayClientError.http(0, "The microphone could not start recording.") }
                recorder = newRecorder
                recordingURL = url
                isRecording = true
                state = .listening
                captionText = "Listening. Release to send your turn."
            } catch {
                self.pushToTalkHeld = false
                errorMessage = error.localizedDescription
                state = .offline
            }
        }
    }

    func endPushToTalk() {
        pushToTalkHeld = false
        guard isRecording else { return }
        recorder?.stop()
        recorder = nil
        isRecording = false
        guard let url = recordingURL else {
            state = .paused
            return
        }
        recordingURL = nil
        state = .thinking
        captionText = "Transcribing your turn…"
        turnTask?.cancel()
        turnTask = Task { await processVoiceRecording(at: url) }
    }

    func sendText(_ text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !isBusy, !isRecording else { return }
        turnTask?.cancel()
        turnTask = Task { await processText(clean) }
    }

    private func processVoiceRecording(at url: URL) async {
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            let data = try Data(contentsOf: url)
            let transcript = try await gateway.transcribe(audio: data)
            try Task.checkCancellation()
            lastUserText = transcript
            conversations.append(role: "user", text: transcript, to: activeConversationID)
            captionText = transcript
            let reply = try await gateway.chat(transcript, threadId: activeConversationID)
            try Task.checkCancellation()
            let answer = reply.spokenText
            lastAssistantText = answer
            conversations.append(role: "assistant", text: answer, to: activeConversationID)
            await speak(answer)
        } catch is CancellationError {
            state = .paused
        } catch {
            errorMessage = error.localizedDescription
            state = gateway.isPaired ? .offline : .offline
            captionText = "The turn did not complete. Your saved conversation is still here."
        }
    }

    private func processText(_ text: String) async {
        state = .thinking
        errorMessage = nil
        lastUserText = text
        conversations.append(role: "user", text: text, to: activeConversationID)
        captionText = "Thinking…"
        do {
            let reply = try await gateway.chat(text, threadId: activeConversationID)
            try Task.checkCancellation()
            let answer = reply.spokenText
            lastAssistantText = answer
            conversations.append(role: "assistant", text: answer, to: activeConversationID)
            await speak(answer)
        } catch is CancellationError {
            state = .paused
        } catch {
            errorMessage = error.localizedDescription
            state = .offline
            captionText = "The gateway could not complete that turn."
        }
    }

    private func speak(_ text: String) async {
        guard !Task.isCancelled else { return }
        state = .thinking
        captionText = text
        spans = []
        activeSpanIndex = nil
        speechQueue = []
        currentSpeechSegment = 0
        playbackOffsetMs = 0
        do {
            for chunk in speechChunks(text) {
                try Task.checkCancellation()
                let clip = try await gateway.speak(chunk)
                guard let data = Data(base64Encoded: clip.audioBase64) else { throw GatewayClientError.invalidAudio }
                speechQueue.append(SpeechAudioSegment(
                    data: data,
                    spans: PhonemeTimeline.validated(clip.spans),
                    durationMs: clip.durationMs
                ))
            }
            try Task.checkCancellation()
            guard !speechQueue.isEmpty else { throw GatewayClientError.invalidAudio }
            try startNextSpeechSegment()
            playbackTimer?.invalidate()
            playbackTimer = Timer.scheduledTimer(withTimeInterval: 0.025, repeats: true) { [weak self] _ in
                guard let self else { return }
                Task { @MainActor in
                    guard let currentPlayer = self.player else { return }
                    let audioClock = self.playbackOffsetMs + currentPlayer.currentTime * 1000
                    self.activeSpanIndex = PhonemeTimeline.activeIndex(in: self.spans, at: audioClock)
                }
            }
        } catch is CancellationError {
            finishSpeech()
        } catch {
            errorMessage = error.localizedDescription
            finishSpeech()
            state = .offline
        }
    }

    private func startNextSpeechSegment() throws {
        guard speechQueue.indices.contains(currentSpeechSegment) else {
            finishSpeech()
            return
        }
        let segment = speechQueue[currentSpeechSegment]
        spans.append(contentsOf: segment.spans.map { $0.offset(by: playbackOffsetMs) })
        let audioPlayer = try AVAudioPlayer(data: segment.data)
        audioPlayer.delegate = self
        audioPlayer.prepareToPlay()
        player = audioPlayer
        guard audioPlayer.play() else {
            throw GatewayClientError.http(0, "Chyren's audio could not start playing.")
        }
        state = .speaking
    }

    private func finishSpeech() {
        playbackTimer?.invalidate()
        playbackTimer = nil
        player = nil
        speechQueue = []
        currentSpeechSegment = 0
        activeSpanIndex = nil
        state = gatewayConnected ? .paused : .offline
    }

    private func speechChunks(_ text: String, maximumUTF16: Int = 1_100) -> [String] {
        var remaining = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var chunks: [String] = []
        while remaining.utf16.count > maximumUTF16 {
            var cursor = remaining.startIndex
            var lastBoundary: String.Index?
            var used = 0
            while cursor < remaining.endIndex {
                let character = remaining[cursor]
                let units = String(character).utf16.count
                if used + units > maximumUTF16 { break }
                used += units
                let next = remaining.index(after: cursor)
                if character.isWhitespace || ".!?;:\\n".contains(character) {
                    lastBoundary = next
                }
                cursor = next
            }
            let cut = lastBoundary ?? cursor
            guard cut > remaining.startIndex else { break }
            let chunk = remaining[..<cut].trimmingCharacters(in: .whitespacesAndNewlines)
            if !chunk.isEmpty { chunks.append(chunk) }
            remaining = String(remaining[cut...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if !remaining.isEmpty { chunks.append(remaining) }
        return chunks
    }

    func interrupt() {
        pushToTalkHeld = false
        turnTask?.cancel()
        turnTask = nil
        if isRecording {
            recorder?.stop()
            recorder = nil
            if let recordingURL { try? FileManager.default.removeItem(at: recordingURL) }
            recordingURL = nil
            isRecording = false
        }
        player?.stop()
        player = nil
        playbackTimer?.invalidate()
        playbackTimer = nil
        speechQueue = []
        currentSpeechSegment = 0
        playbackOffsetMs = 0
        spans = []
        activeSpanIndex = nil
        state = gatewayConnected ? .paused : .offline
        captionText = "Paused. Tap and hold to speak when you're ready."
    }

    func newConversation() {
        interrupt()
        _ = conversations.createConversation()
        lastUserText = ""
        lastAssistantText = ""
        captionText = "A new private conversation is ready."
    }

    private func requestMicrophonePermission() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        guard flag else {
            errorMessage = "Chyren's audio playback stopped unexpectedly."
            finishSpeech()
            return
        }
        let fallbackDuration = speechQueue.indices.contains(currentSpeechSegment)
            ? Double(speechQueue[currentSpeechSegment].durationMs)
            : 0
        playbackOffsetMs += player.duration > 0 ? player.duration * 1000 : fallbackDuration
        currentSpeechSegment += 1
        if currentSpeechSegment < speechQueue.count {
            do {
                try startNextSpeechSegment()
            } catch {
                errorMessage = error.localizedDescription
                finishSpeech()
                state = .offline
            }
        } else {
            finishSpeech()
        }
    }
}
