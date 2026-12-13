import Foundation
import AVFoundation
import Combine

enum AppSheet: String, Identifiable, Equatable {
    case memory, crew, portal, settings, typed
    var id: String { rawValue }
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
        captionText = "Preparing Chyren's voice…"
        do {
            let clip = try await gateway.speak(text)
            try Task.checkCancellation()
            guard let data = Data(base64Encoded: clip.audioBase64) else { throw GatewayClientError.invalidAudio }
            spans = PhonemeTimeline.validated(clip.spans)
            activeSpanIndex = nil
            captionText = clip.text.isEmpty ? text : clip.text
            let audioPlayer = try AVAudioPlayer(data: data)
            audioPlayer.delegate = self
            audioPlayer.prepareToPlay()
            player = audioPlayer
            state = .speaking
            guard audioPlayer.play() else { throw GatewayClientError.http(0, "Chyren's audio could not start playing.") }
            playbackTimer?.invalidate()
            playbackTimer = Timer.scheduledTimer(withTimeInterval: 0.025, repeats: true) { [weak self, weak audioPlayer] _ in
                guard let self, let audioPlayer else { return }
                Task { @MainActor in
                    self.activeSpanIndex = PhonemeTimeline.activeIndex(in: self.spans, at: audioPlayer.currentTime * 1000)
                }
            }
        } catch is CancellationError {
            state = .paused
        } catch {
            errorMessage = error.localizedDescription
            state = .offline
        }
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
        playbackTimer?.invalidate()
        playbackTimer = nil
        activeSpanIndex = nil
        self.player = nil
        state = gatewayConnected ? .paused : .offline
    }
}
