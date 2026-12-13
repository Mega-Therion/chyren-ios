import Foundation
import AVFoundation
import Combine
import os

enum AppSheet: String, Identifiable, Equatable {
    case menu, chatHome, memory, ledgerEntry, crew, portal, privacy, settings, typed, outbox
    var id: String { rawValue }
}

private struct SpeechAudioSegment {
    let data: Data
    let spans: [SpeechSpan]
    let durationMs: Double
}

@MainActor
final class ChyrenModel: NSObject, ObservableObject, @preconcurrency AVAudioPlayerDelegate, @preconcurrency AVAudioRecorderDelegate {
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
    @Published var microphonePermission: AVAudioSession.RecordPermission = .undetermined
    @Published var memoryStore: MemoryStore
    @Published var memoryEnabled: Bool
    @Published var pendingOutboxCount = 0
    @Published var voiceTurnPhase: VoiceTurnPhase = .idle
    @Published var speechVideoPlayer: AVQueuePlayer?
    @Published var forcePortraitFallback = false

    let gateway: GatewayServicing
    let conversations: ConversationStore
    let outboxStore: OutboxStore

    @Published var isDrainingOutbox = false
    private var outboxReconnectTask: Task<Void, Never>?
    private var isRefreshingConnection = false
    private var appIsActive = true
    private var recorder: AVAudioRecorder?
    private var recordingURL: URL?
    private var player: AVAudioPlayer?
    private var playbackTimer: Timer?
    private var speechQueue: [SpeechAudioSegment] = []
    private var currentSpeechSegment = 0
    private var playbackOffsetMs = 0.0
    private var speechSynthesisFinished = false
    private var speechSynthesisTask: Task<Void, Never>?
    private var videoSynthesisTask: Task<Void, Never>?
    private var videoItemObserver: NSObjectProtocol?
    private var videoTimeObserver: Any?
    private var videoItemFiles: [ObjectIdentifier: URL] = [:]
    private var videoSynthesisFinished = false
    private var pendingAudioFallbackChunks: [String]?
    private var videoPlaybackOffsetMs = 0.0

    private var turnTask: Task<Void, Never>?
    private var pushToTalkHeld = false
    private var operationGate = TurnGenerationGate()
    private var activeOperationID: UInt64 { operationGate.current }
    private var activeSpeechOperationID: UInt64?
    private var voiceStateMachine = VoiceTurnStateMachine()
    private var latencyLedger = VoiceLatencyLedger()
    private let voiceLogger = Logger(subsystem: "com.megatherion.chyren", category: "voice-latency")
    private var audioObservers: [NSObjectProtocol] = []

    var activeConversationID: String { conversations.ensureActiveConversationID() }
    var outboxTargetsCurrentGateway: Bool {
        !outboxStore.pending.isEmpty && outboxStore.pending.allSatisfy { $0.gatewayBaseURL == gateway.baseURLString }
    }
    var canRetryOutbox: Bool {
        guard gatewayConnected, let first = outboxStore.pending.first else { return false }
        return first.gatewayBaseURL == gateway.baseURLString
    }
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

    override convenience init() {
        self.init(
            gateway: GatewayClient(),
            conversations: ConversationStore(),
            outboxStore: OutboxStore(),
            memoryStore: MemoryStore()
        )
    }

    /// Explicit composition seam for previews and deterministic app-level tests.
    init(
        gateway: GatewayServicing,
        conversations: ConversationStore,
        outboxStore: OutboxStore,
        memoryStore: MemoryStore
    ) {
        self.gateway = gateway
        self.conversations = conversations
        self.outboxStore = outboxStore
        self.memoryStore = memoryStore
        memoryEnabled = UserDefaults.standard.object(forKey: "chyren.memory.enabled") as? Bool ?? false
        state = .paused
        microphonePermission = AVAudioSession.sharedInstance().recordPermission
        super.init()
        installAudioSessionObservers()
        pendingOutboxCount = outboxStore.pending.count
        if !gateway.isPaired { state = .offline }
    }

    func refreshConnection() async {
        guard !isRefreshingConnection else { return }
        isRefreshingConnection = true
        defer { isRefreshingConnection = false }
        do {
            let health = try await gateway.health()
            guard health.ok else { throw GatewayClientError.http(503, "Gateway health check failed.") }
            guard gateway.isPaired else {
                gatewayConnected = false
                gatewayLabel = "Gateway reachable · not paired"
                state = .offline
                captionText = "Gateway reachable. Pair this device in Settings with a one-time code."
                return
            }
            let identity = try await gateway.identity()
            gatewayConnected = true
            gatewayLabel = identity.label
            if state == .offline { state = .paused }
            if !isBusy && !isRecording { await retryOutbox() }
        } catch {
            gatewayConnected = false
            gatewayLabel = gateway.isPaired ? "Gateway unreachable" : "Not paired"
            if state != .listening && state != .speaking && state != .thinking { state = .offline }
            captionText = pendingOutboxCount > 0
                ? (outboxStore.pending.first?.gatewayBaseURL == gateway.baseURLString
                    ? "\(pendingOutboxCount) message(s) are waiting for this gateway."
                    : "\(pendingOutboxCount) queued message(s) target another gateway. Review the outbox before retrying.")
                : (gateway.isPaired ? "Gateway offline. Reconnect to continue." : "Pair with your Chyren gateway in Settings to begin.")
            startOutboxReconnectMonitor()
        }
    }

    func updateGatewayURL(_ value: String) { gateway.baseURLString = value }

    func pair(code: String) async {
        isPairing = true
        defer { isPairing = false }
        do {
            try await gateway.pair(code: code)
            await refreshConnection()
            startOutboxReconnectMonitor()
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
        outboxReconnectTask?.cancel()
        outboxReconnectTask = nil
        outboxStore.clear()
        syncOutboxCount()
        gatewayLabel = "Not paired"
        state = .offline
    }

    func beginPushToTalk() {
        guard !isRecording, !isBusy, !pushToTalkHeld else { return }
        pushToTalkHeld = true
        guard gatewayConnected, gateway.isPaired else {
            errorMessage = "Pair this device with the Chyren gateway in Settings before speaking."
            pushToTalkHeld = false
            state = .offline
            return
        }
        errorMessage = nil
        let operationID = operationGate.begin()
        beginVoiceMetrics()
        turnTask = Task {
            let granted = await requestMicrophoneAccess()
            guard self.activeOperationID == operationID, self.pushToTalkHeld else { return }
            guard granted else {
                self.pushToTalkHeld = false
                errorMessage = "Microphone access is off. Allow it in Settings to speak to Chyren."
                state = .paused
                transitionVoice(to: .error)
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
                newRecorder.delegate = self
                newRecorder.prepareToRecord()
                guard newRecorder.record(forDuration: 90) else { throw GatewayClientError.http(0, "The microphone could not start recording.") }
                recorder = newRecorder
                recordingURL = url
                isRecording = true
                state = .listening
                forcePortraitFallback = false
                transitionVoice(to: .listening)
                markLatency(.micStarted, turnID: operationID)
                captionText = "Listening. Release to send your turn."
            } catch {
                guard self.activeOperationID == operationID else { return }
                self.pushToTalkHeld = false
                try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
                errorMessage = error.localizedDescription
                state = .offline
                transitionVoice(to: .error)
            }
        }
    }

    func endPushToTalk() {
        pushToTalkHeld = false
        guard isRecording else { return }
        isRecording = false
        let completedRecorder = recorder
        recorder = nil
        completedRecorder?.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        guard let url = recordingURL else {
            state = .paused
            return
        }
        recordingURL = nil
        state = .thinking
        transitionVoice(to: .thinking)
        captionText = "Transcribing your turn…"
        turnTask?.cancel()
        let operationID = activeOperationID
        turnTask = Task { await processVoiceRecording(at: url, operationID: operationID) }
    }

    func sendText(_ text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !isBusy, !isRecording else { return }
        let conversationID = activeConversationID
        lastAssistantText = ""
        if !gatewayConnected {
            conversations.append(role: "user", text: clean, to: conversationID)
            _ = outboxStore.enqueue(text: clean, conversationID: conversationID, gatewayBaseURL: gateway.baseURLString)
            syncOutboxCount()
            lastUserText = clean
            errorMessage = nil
            state = .offline
            if !gateway.isPaired {
                captionText = "Saved locally for \(gateway.baseURLString). Pair with this gateway to send, or delete the message if you choose another gateway."
            } else if outboxStore.pending.allSatisfy({ $0.gatewayBaseURL == gateway.baseURLString }) {
                captionText = pendingOutboxCount == 1
                    ? "Saved locally. This message will send when this gateway reconnects."
                    : "\(pendingOutboxCount) messages are waiting for this gateway."
            } else {
                captionText = "The outbox contains messages for different gateways. Review it before retrying."
            }
            return
        }
        turnTask?.cancel()
        speechSynthesisTask?.cancel()
        videoSynthesisTask?.cancel()
        let operationID = operationGate.begin()
        beginVoiceMetrics()
        transitionVoice(to: .thinking)
        activeSpeechOperationID = nil
        turnTask = Task { await processText(clean, operationID: operationID, conversationID: conversationID) }
    }

    private func processVoiceRecording(at url: URL, operationID: UUID) async {
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            let data = try Data(contentsOf: url)
            let transcript = try await withStageTimeout(seconds: 20, stage: "STT final") {
                try await self.gateway.transcribe(audio: data)
            }
            try Task.checkCancellation()
            guard operationGate.accepts(operationID) else { return }
            markLatency(.sttFinal, turnID: operationID)
            lastUserText = transcript
            conversations.append(role: "user", text: transcript, to: activeConversationID)
            captionText = transcript
            let reply = try await withStageTimeout(seconds: 45, stage: "gateway response") {
                try await self.gateway.chat(transcript, threadId: self.activeConversationID)
            }
            try Task.checkCancellation()
            guard operationGate.accepts(operationID) else { return }
            markLatency(.gatewayReply, turnID: operationID)
            let answer = reply.spokenText
            lastAssistantText = answer
            conversations.append(role: "assistant", text: answer, to: activeConversationID)
            await speak(answer, operationID: operationID)
        } catch is CancellationError {
            guard activeOperationID == operationID else { return }
            state = .paused
        } catch {
            guard activeOperationID == operationID else { return }
            errorMessage = error.localizedDescription
            state = .offline
            transitionVoice(to: .error)
            captionText = "The turn did not complete. Your saved conversation is still here."
        }
    }

    private func processText(_ text: String, operationID: UUID, conversationID: String) async {
        guard activeOperationID == operationID else { return }
        state = .thinking
        errorMessage = nil
        lastUserText = text
        lastAssistantText = ""
        conversations.append(role: "user", text: text, to: conversationID)
        captionText = "Thinking…"
        do {
            let reply = try await withStageTimeout(seconds: 45, stage: "gateway response") {
                try await self.gateway.chat(text, threadId: conversationID)
            }
            try Task.checkCancellation()
            guard operationGate.accepts(operationID) else { return }
            markLatency(.gatewayReply, turnID: operationID)
            let answer = reply.spokenText
            guard !answer.isEmpty else { throw GatewayClientError.emptyAnswer }
            lastAssistantText = answer
            conversations.append(role: "assistant", text: answer, to: conversationID)
            await speak(answer, operationID: operationID)
        } catch is CancellationError {
            guard activeOperationID == operationID else { return }
            state = .paused
        } catch {
            guard activeOperationID == operationID else { return }
            if isRetryableGatewayFailure(error) {
                _ = outboxStore.enqueue(text: text, conversationID: conversationID, gatewayBaseURL: gateway.baseURLString)
                gatewayConnected = false
                gatewayLabel = "Gateway unreachable"
                syncOutboxCount()
                errorMessage = nil
                state = .offline
                captionText = "Connection lost. Your message is saved locally and will send when the gateway reconnects."
            } else {
                errorMessage = error.localizedDescription
                state = .offline
                transitionVoice(to: .error)
                captionText = "The gateway could not complete that turn."
            }
        }
    }

    func retryOutbox() async {
        guard gatewayConnected, !isDrainingOutbox, !outboxStore.pending.isEmpty else { return }
        isDrainingOutbox = true
        defer { isDrainingOutbox = false }

        for item in outboxStore.pending {
            guard outboxStore.pending.contains(where: { $0.id == item.id }) else { break }
            guard item.gatewayBaseURL == gateway.baseURLString else {
                errorMessage = "This queued message belongs to a different or unknown gateway. Switch back to that gateway or delete the message from the outbox."
                state = .offline
                captionText = "Outbox paused: the gateway URL changed. No message was sent to the new gateway."
                break
            }
            do {
                let reply = try await gateway.chat(item.text, threadId: item.conversationID)
                guard outboxStore.pending.contains(where: { $0.id == item.id }) else { break }
                let answer = reply.spokenText
                guard !answer.isEmpty else { throw GatewayClientError.emptyAnswer }
                conversations.append(role: "assistant", text: answer, to: item.conversationID)
                outboxStore.remove(id: item.id)
                syncOutboxCount()
                if conversations.activeConversationID == item.conversationID {
                    lastAssistantText = answer
                }
                captionText = "A queued message was delivered."
            } catch {
                if isRetryableGatewayFailure(error) {
                    gatewayConnected = false
                    gatewayLabel = "Gateway unreachable"
                    errorMessage = nil
                    state = .offline
                    captionText = "The gateway is still unavailable. Your queued messages remain on this device."
                    startOutboxReconnectMonitor()
                } else {
                    errorMessage = error.localizedDescription
                    state = .offline
                    captionText = "A queued message could not be delivered. Review it in the outbox."
                }
                break
            }
        }
        if outboxStore.pending.isEmpty && gatewayConnected {
            captionText = "All queued messages have been delivered."
            if state == .offline { state = .paused }
        }
    }

    func removeOutboxMessage(id: String) {
        outboxStore.remove(id: id)
        syncOutboxCount()
    }

    private func syncOutboxCount() {
        pendingOutboxCount = outboxStore.pending.count
        if pendingOutboxCount == 0 {
            outboxReconnectTask?.cancel()
            outboxReconnectTask = nil
        } else if !gatewayConnected {
            startOutboxReconnectMonitor()
        }
    }

    func setAppActive(_ active: Bool) {
        appIsActive = active
        if !active {
            stopOutboxReconnectMonitor()
            if isRecording || isBusy { interrupt() }
        } else {
            refreshMicrophonePermissionStatus()
        }
    }

    func stopOutboxReconnectMonitor() {
        outboxReconnectTask?.cancel()
        outboxReconnectTask = nil
    }

    func startOutboxReconnectMonitor() {
        guard appIsActive, outboxReconnectTask == nil, pendingOutboxCount > 0, !gatewayConnected, gateway.isPaired else { return }
        outboxReconnectTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                guard self.pendingOutboxCount > 0, !self.gatewayConnected else {
                    self.outboxReconnectTask = nil
                    return
                }
                if !self.isBusy && !self.isRecording {
                    await self.refreshConnection()
                }
                guard self.pendingOutboxCount > 0, !self.gatewayConnected else {
                    self.outboxReconnectTask = nil
                    return
                }
                do {
                    try await Task.sleep(nanoseconds: 30_000_000_000)
                } catch {
                    return
                }
            }
        }
    }

    private func isRetryableGatewayFailure(_ error: Error) -> Bool {
        if error is URLError { return true }
        if let gatewayError = error as? GatewayClientError,
           case .http(let status, _) = gatewayError {
            return status == 408 || status == 425 || status == 429 || status >= 500
        }
        return false
    }

    private func speak(_ text: String, operationID: UUID) async {
        guard !Task.isCancelled, activeOperationID == operationID else { return }
        speechSynthesisTask?.cancel()
        speechSynthesisTask = nil
        activeSpeechOperationID = operationID
        state = .thinking
        captionText = "Preparing Chyren's voice…"
        spans = []
        activeSpanIndex = nil
        speechQueue = []
        currentSpeechSegment = 0
        playbackOffsetMs = 0
        speechSynthesisFinished = false

        do {
            let chunks = SpeechTextChunker.split(text)
            guard let firstChunk = chunks.first else { throw GatewayClientError.emptyAnswer }
            let firstClip = try await gateway.speak(firstChunk)
            try Task.checkCancellation()
            guard activeOperationID == operationID else { return }
            guard let firstAudio = Data(base64Encoded: firstClip.audioBase64) else {
                throw GatewayClientError.invalidAudio
            }
            speechQueue.append(SpeechAudioSegment(
                data: firstAudio,
                spans: PhonemeTimeline.validated(firstClip.spans),
                durationMs: firstClip.durationMs
            ))
            captionText = firstClip.text.isEmpty ? firstChunk : firstClip.text
            speechSynthesisFinished = chunks.count == 1
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetooth])
            try audioSession.setActive(true)
            try startNextSpeechSegment()
            ensurePlaybackTimer()

            if chunks.count > 1 {
                speechSynthesisTask = Task { await self.synthesizeRemaining(Array(chunks.dropFirst()), operationID: operationID) }
            }
        } catch is CancellationError {
            guard activeOperationID == operationID else { return }
            finishSpeech(expectedOperationID: operationID)
        } catch {
            guard activeOperationID == operationID else { return }
            errorMessage = error.localizedDescription
            finishSpeech(expectedOperationID: operationID)
            state = .offline
        }
    }

    private func synthesizeRemaining(_ chunks: [String], operationID: UUID) async {
        guard activeOperationID == operationID, activeSpeechOperationID == operationID else { return }
        do {
            for chunk in chunks {
                try Task.checkCancellation()
                let clip = try await gateway.speak(chunk)
                try Task.checkCancellation()
                guard activeOperationID == operationID, activeSpeechOperationID == operationID else { return }
                guard let audio = Data(base64Encoded: clip.audioBase64) else {
                    throw GatewayClientError.invalidAudio
                }
                speechQueue.append(SpeechAudioSegment(
                    data: audio,
                    spans: PhonemeTimeline.validated(clip.spans),
                    durationMs: clip.durationMs
                ))
                let spoken = clip.text.isEmpty ? chunk : clip.text
                if !spoken.isEmpty {
                    captionText = captionText.isEmpty ? spoken : captionText + " " + spoken
                }
                if player == nil {
                    try startNextSpeechSegment()
                    ensurePlaybackTimer()
                }
            }
            guard activeOperationID == operationID, activeSpeechOperationID == operationID else { return }
            speechSynthesisFinished = true
            speechSynthesisTask = nil
            if player == nil && currentSpeechSegment >= speechQueue.count {
                finishSpeech(expectedOperationID: operationID)
            }
        } catch is CancellationError {
            guard activeOperationID == operationID else { return }
            finishSpeech(expectedOperationID: operationID)
        } catch {
            guard activeOperationID == operationID else { return }
            errorMessage = error.localizedDescription
            finishSpeech(expectedOperationID: operationID)
            state = .offline
        }
    }

    private func startNextSpeechSegment() throws {
        guard activeSpeechOperationID == activeOperationID else { return }
        guard speechQueue.indices.contains(currentSpeechSegment) else {
            player = nil
            if speechSynthesisFinished {
                finishSpeech(expectedOperationID: activeOperationID)
            } else {
                state = .thinking
            }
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

    private func ensurePlaybackTimer() {
        guard playbackTimer == nil else { return }
        playbackTimer = Timer.scheduledTimer(withTimeInterval: 0.025, repeats: true) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                guard self.activeSpeechOperationID == self.activeOperationID,
                      let currentPlayer = self.player else {
                    self.activeSpanIndex = nil
                    return
                }
                let audioClock = self.playbackOffsetMs + currentPlayer.currentTime * 1000
                self.activeSpanIndex = PhonemeTimeline.activeIndex(in: self.spans, at: audioClock)
            }
        }
    }

    private func finishSpeech(expectedOperationID: UUID? = nil) {
        if let expectedOperationID, activeOperationID != expectedOperationID { return }
        playbackTimer?.invalidate()
        playbackTimer = nil
        player?.stop()
        player = nil
        speechQueue = []
        currentSpeechSegment = 0
        playbackOffsetMs = 0
        speechSynthesisFinished = true
        speechSynthesisTask = nil
        activeSpeechOperationID = nil
        activeSpanIndex = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        state = gatewayConnected ? .paused : .offline
    }

    func interrupt() {
        pushToTalkHeld = false
        activeOperationID = UUID()
        activeSpeechOperationID = nil
        speechSynthesisTask?.cancel()
        speechSynthesisTask = nil
        turnTask?.cancel()
        turnTask = nil
        if isRecording {
            isRecording = false
            let activeRecorder = recorder
            recorder = nil
            activeRecorder?.stop()
            if let recordingURL { try? FileManager.default.removeItem(at: recordingURL) }
            recordingURL = nil
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
        player?.stop()
        player = nil
        playbackTimer?.invalidate()
        playbackTimer = nil
        speechQueue = []
        currentSpeechSegment = 0
        playbackOffsetMs = 0
        speechSynthesisFinished = false
        spans = []
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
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

    func selectConversation(_ id: String) {
        interrupt()
        conversations.select(id)
        guard let conversation = conversations.conversations.first(where: { $0.id == id }) else { return }
        lastUserText = conversation.messages.last(where: { $0.role == "user" })?.text ?? ""
        lastAssistantText = conversation.messages.last(where: { $0.role == "assistant" })?.text ?? ""
        captionText = lastAssistantText.isEmpty ? lastUserText : lastAssistantText
        if captionText.isEmpty { captionText = "This conversation is ready." }
    }

    func setMemoryEnabled(_ enabled: Bool) {
        memoryEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: "chyren.memory.enabled")
    }

    func saveLastAssistantToMemory() {
        guard memoryEnabled else {
            errorMessage = "Enable local memory in Privacy & Permissions before saving."
            return
        }
        guard !lastAssistantText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        _ = memoryStore.add(title: "", content: lastAssistantText, sourceConversationID: activeConversationID)
        errorMessage = nil
        captionText = "Saved to your local memory ledger."
    }

    func saveMemoryEntry(title: String, content: String, editingID: String? = nil) {
        guard memoryEnabled else {
            errorMessage = "Enable local memory in Privacy & Permissions before saving."
            return
        }
        if let editingID {
            memoryStore.update(id: editingID, title: title, content: content)
        } else {
            _ = memoryStore.add(title: title, content: content, sourceConversationID: conversations.activeConversationID)
        }
        errorMessage = nil
        captionText = "Saved to your local memory ledger."
    }

    func deleteMemoryEntry(id: String) {
        memoryStore.delete(id: id)
    }

    func deleteSavedMemory() {
        memoryStore.deleteAll()
        captionText = "Saved memory has been cleared from this device."
    }

    func deleteChatHistory() {
        interrupt()
        conversations.deleteAll()
        outboxStore.clear()
        syncOutboxCount()
        lastUserText = ""
        lastAssistantText = ""
        captionText = "Local chat history and unsent messages have been cleared from this device."
    }

    func exportDataURL() -> URL? {
        try? conversations.exportURL(memoryEntries: memoryStore.entries, pendingOutbox: outboxStore.pending)
    }

    var microphonePermissionLabel: String {
        switch microphonePermission {
        case .granted: return "Allowed"
        case .denied: return "Denied"
        case .undetermined: return "Not requested"
        @unknown default: return "Unknown"
        }
    }

    func refreshMicrophonePermissionStatus() {
        microphonePermission = AVAudioSession.sharedInstance().recordPermission
    }

    func requestMicrophoneAccess() async -> Bool {
        let granted = await requestMicrophonePermission()
        microphonePermission = granted ? .granted : .denied
        return granted
    }

    private func requestMicrophonePermission() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }

    func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        guard recorder === self.recorder, isRecording else { return }
        if flag {
            endPushToTalk()
        } else {
            isRecording = false
            self.recorder = nil
            if let recordingURL { try? FileManager.default.removeItem(at: recordingURL) }
            recordingURL = nil
            pushToTalkHeld = false
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            errorMessage = "The microphone recording did not finish successfully."
            state = .offline
        }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        guard player === self.player, activeSpeechOperationID == activeOperationID else { return }
        guard flag else {
            errorMessage = "Chyren's audio playback stopped unexpectedly."
            finishSpeech(expectedOperationID: activeOperationID)
            state = .offline
            return
        }
        let fallbackDuration = speechQueue.indices.contains(currentSpeechSegment)
            ? speechQueue[currentSpeechSegment].durationMs
            : 0
        playbackOffsetMs += player.duration > 0 ? player.duration * 1000 : fallbackDuration
        currentSpeechSegment += 1
        self.player = nil
        do {
            try startNextSpeechSegment()
        } catch {
            errorMessage = error.localizedDescription
            finishSpeech()
            state = .offline
        }
    }
}
