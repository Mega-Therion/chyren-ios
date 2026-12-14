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
final class ChyrenModel: NSObject, ObservableObject, AVAudioPlayerDelegate, AVAudioRecorderDelegate {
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
    @Published var microphonePermission: AVAudioApplication.recordPermission = .undetermined
    @Published var memoryStore: MemoryStore
    @Published var memoryEnabled: Bool
    @Published var safetyStore: LocalSafetyStore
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
    private var videoItemByteCounts: [ObjectIdentifier: Int] = [:]
    private var queuedVideoBytes = 0
    private var videoFallbackAudio: [ObjectIdentifier: SpeechAudioSegment] = [:]
    private var videoStatusObservations: [ObjectIdentifier: NSKeyValueObservation] = [:]
    private var resumingVideoAfterAudioFallback = false
    private var videoPlaybackDegraded = false
    private var videoSynthesisFinished = false
    private var pendingAudioFallbackChunks: [String]?
    private var videoPlaybackOffsetMs = 0.0

    private var turnTask: Task<Void, Never>?
    private var pushToTalkHeld = false
    private var operationGate = TurnGenerationGate()
    private var activeOperationID: UInt64 { operationGate.current }
    private var activeSpeechOperationID: UInt64?
    private var voiceStateMachine = VoiceTurnStateMachine()
    private var shouldDegradeVideoForDeviceState: Bool {
        let thermal = ProcessInfo.processInfo.thermalState
        return ProcessInfo.processInfo.isLowPowerModeEnabled || thermal == .serious || thermal == .critical
    }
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
        memoryStore: MemoryStore,
        safetyStore: LocalSafetyStore? = nil
    ) {
        self.gateway = gateway
        self.conversations = conversations
        self.outboxStore = outboxStore
        self.memoryStore = memoryStore
        self.safetyStore = safetyStore ?? LocalSafetyStore()
        let memoryWasEnabled = UserDefaults.standard.object(forKey: "chyren.memory.enabled") as? Bool ?? LocalMemoryConsentPolicy.defaultEnabled
        memoryEnabled = memoryWasEnabled
        state = .paused
        microphonePermission = AVAudioApplication.shared.recordPermission
        super.init()
        if !memoryWasEnabled, !memoryStore.deleteAll() {
            errorMessage = "Local memory is off, but Chyren could not verify deletion of the previous protected memory file."
        }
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
        let tokenRemoved = gateway.forgetDevice()
        gatewayConnected = false
        outboxReconnectTask?.cancel()
        outboxReconnectTask = nil
        let outboxRemoved = outboxStore.clear()
        syncOutboxCount()
        gatewayLabel = "Not paired"
        state = .offline
        if tokenRemoved && outboxRemoved {
            errorMessage = nil
            captionText = "The paired token was removed from this iPhone and the local outbox was cleared. The gateway token was not remotely revoked."
        } else {
            errorMessage = "Chyren could not verify removal of every local credential or queued message. Review local storage before sharing this device."
            captionText = "Local device removal is incomplete."
        }
    }

    func beginPushToTalk() {
        guard !isRecording, !isBusy, !pushToTalkHeld else { return }
        let conversationID = activeConversationID
        guard !safetyStore.isConversationBlocked(conversationID) else {
            errorMessage = "This conversation is locally blocked on this iPhone. Unblock it or start a new conversation to continue."
            return
        }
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
                let url = try ProtectedLocalStore.shared.makeProtectedTemporaryFileURL(fileName: "chyren-input-\(UUID().uuidString).m4a")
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
            errorMessage = "The microphone recording did not produce an audio file."
            state = .paused
            transitionVoice(to: .error)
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
        guard !safetyStore.isConversationBlocked(conversationID) else {
            errorMessage = "This conversation is locally blocked on this iPhone. Unblock it or start a new conversation to continue."
            return
        }
        lastAssistantText = ""
        if !gatewayConnected {
            guard conversations.append(role: "user", text: clean, to: conversationID) else {
                errorMessage = "The message could not be saved to protected local chat history. It was not queued or sent."
                captionText = "Local storage failed; your message is not saved."
                return
            }
            guard outboxStore.enqueue(text: clean, conversationID: conversationID, gatewayBaseURL: gateway.baseURLString) != nil else {
                syncOutboxCount()
                errorMessage = "The message is in local chat history but could not be saved to the protected offline outbox. Retry when connected."
                captionText = "Offline queue storage failed; the message was not queued."
                return
            }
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

    private func processVoiceRecording(at url: URL, operationID: UInt64) async {
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            let data = try Data(contentsOf: url)
            let transcript = try await withStageTimeout(seconds: VoiceStageDeadline.sttFinal.seconds, stage: "STT final") {
                try await self.gateway.transcribe(audio: data)
            }
            try Task.checkCancellation()
            guard operationGate.accepts(operationID) else { return }
            markLatency(.sttFinal, turnID: operationID)
            lastUserText = transcript
            guard conversations.append(role: "user", text: transcript, to: activeConversationID) else {
                errorMessage = "The transcript was received but could not be saved to protected local chat history. No chat request was sent."
                state = .offline
                transitionVoice(to: .error)
                return
            }
            captionText = transcript
            let reply = try await withStageTimeout(seconds: VoiceStageDeadline.gatewayReply.seconds, stage: "gateway response") {
                try await self.gateway.chat(transcript, threadId: self.activeConversationID)
            }
            try Task.checkCancellation()
            guard operationGate.accepts(operationID) else { return }
            markLatency(.gatewayReply, turnID: operationID)
            if reply.shouldWithholdForSafety {
                errorMessage = reply.safety?.reason ?? "The gateway safety filter withheld this response."
                captionText = "The gateway withheld a response. You can report it from the conversation."
                transitionVoice(to: .error)
                state = .paused
                return
            }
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

    private func processText(_ text: String, operationID: UInt64, conversationID: String) async {
        guard activeOperationID == operationID else { return }
        state = .thinking
        errorMessage = nil
        lastUserText = text
        lastAssistantText = ""
        guard conversations.append(role: "user", text: text, to: conversationID) else {
            errorMessage = "This message could not be saved to protected local chat history. It was not sent."
            state = .offline
            transitionVoice(to: .error)
            return
        }
        captionText = "Thinking…"
        do {
            let reply = try await withStageTimeout(seconds: VoiceStageDeadline.gatewayReply.seconds, stage: "gateway response") {
                try await self.gateway.chat(text, threadId: conversationID)
            }
            try Task.checkCancellation()
            guard operationGate.accepts(operationID) else { return }
            markLatency(.gatewayReply, turnID: operationID)
            if reply.shouldWithholdForSafety {
                errorMessage = reply.safety?.reason ?? "The gateway safety filter withheld this response."
                captionText = "The gateway withheld a response. You can report it from the conversation."
                transitionVoice(to: .error)
                state = .paused
                return
            }
            let answer = reply.spokenText
            guard !answer.isEmpty else { throw GatewayClientError.emptyAnswer }
            lastAssistantText = answer
            if !conversations.append(role: "assistant", text: answer, to: conversationID) {
                errorMessage = "The response was received but could not be saved to local chat history. It can be exported only if still visible in this session."
                captionText = "Response received; local transcript storage failed."
            }
            await speak(answer, operationID: operationID)
        } catch is CancellationError {
            guard activeOperationID == operationID else { return }
            state = .paused
        } catch {
            guard activeOperationID == operationID else { return }
            if isRetryableGatewayFailure(error) {
                let queued = outboxStore.enqueue(text: text, conversationID: conversationID, gatewayBaseURL: gateway.baseURLString) != nil
                gatewayConnected = false
                gatewayLabel = "Gateway unreachable"
                syncOutboxCount()
                state = .offline
                transitionVoice(to: .error)
                if queued {
                    errorMessage = nil
                    captionText = "Connection lost. Your message is saved in the protected outbox for this gateway."
                } else {
                    errorMessage = "Connection was lost and the message could not be saved in the protected outbox. It will not be retried automatically."
                    captionText = "Outbox storage failed. Copy or retry the message when connected."
                }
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
            if safetyStore.isConversationBlocked(item.conversationID) {
                guard outboxStore.remove(id: item.id) else {
                    errorMessage = "A queued message for a locally blocked conversation could not be removed from protected storage. It will remain unsent."
                    captionText = "Outbox cleanup needs attention."
                    break
                }
                syncOutboxCount()
                continue
            }
            guard item.gatewayBaseURL == gateway.baseURLString else {
                errorMessage = "This queued message belongs to a different or unknown gateway. Switch back to that gateway or delete the message from the outbox."
                state = .offline
                captionText = "Outbox paused: the gateway URL changed. No message was sent to the new gateway."
                break
            }
            do {
                let reply = try await gateway.chat(item.text, threadId: item.conversationID)
                guard outboxStore.pending.contains(where: { $0.id == item.id }) else { break }
                if reply.shouldWithholdForSafety {
                    guard outboxStore.remove(id: item.id) else {
                        errorMessage = "The gateway withheld this queued response, but the processed outbox item could not be cleared locally."
                        captionText = "Safety response withheld; outbox cleanup failed."
                        break
                    }
                    syncOutboxCount()
                    errorMessage = reply.safety?.reason ?? "The gateway withheld the response under its safety policy."
                    captionText = "The gateway withheld a queued response. It was not spoken or added to local chat."
                    break
                }
                let answer = reply.spokenText
                guard !answer.isEmpty else { throw GatewayClientError.emptyAnswer }
                guard conversations.append(role: "assistant", text: answer, to: item.conversationID) else {
                    errorMessage = "The gateway answered, but the response could not be saved locally. The queued message remains and may be delivered again if retried."
                    captionText = "Local chat storage failed after delivery; review before retrying to avoid a duplicate request."
                    break
                }
                guard outboxStore.remove(id: item.id) else {
                    errorMessage = "The response was saved, but the outbox item could not be removed. Review it before retrying to avoid a duplicate request."
                    captionText = "Outbox cleanup failed after delivery."
                    break
                }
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
        guard outboxStore.remove(id: id) else {
            errorMessage = "The queued message could not be deleted from protected local storage."
            return
        }
        errorMessage = nil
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

    private func transitionVoice(to next: VoiceTurnPhase) {
        if !voiceStateMachine.transition(to: next) {
            voiceLogger.error("illegal voice transition from=\(self.voiceStateMachine.phase.rawValue, privacy: .public) to=\(next.rawValue, privacy: .public)")
            _ = voiceStateMachine.transition(to: .error)
        }
        voiceTurnPhase = voiceStateMachine.phase
    }

    private func beginVoiceMetrics() {
        latencyLedger.begin(at: ProcessInfo.processInfo.systemUptime)
    }

    private func markLatency(_ stage: VoiceLatencyStage, turnID: UInt64) {
        guard operationGate.accepts(turnID), latencyLedger.elapsedMs(for: stage) == nil,
              let elapsed = latencyLedger.mark(stage, at: ProcessInfo.processInfo.systemUptime) else { return }
        voiceLogger.info("turn=\(turnID, privacy: .public) stage=\(stage.rawValue, privacy: .public) elapsed_ms=\(Int(elapsed), privacy: .public) target_ms=\(Int(stage.targetMs), privacy: .public) over_target=\(elapsed > stage.targetMs, privacy: .public)")
    }

    private func withStageTimeout<T>(
        seconds: TimeInterval,
        stage: String,
        operation: @escaping @MainActor () async throws -> T
    ) async throws -> T {
        var timedOut = false
        let work = Task { @MainActor in try await operation() }
        let timer = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            timedOut = true
            work.cancel()
        }
        do {
            let result = try await withTaskCancellationHandler {
                try await work.value
            } onCancel: {
                work.cancel()
                timer.cancel()
            }
            timer.cancel()
            if timedOut { throw GatewayClientError.stageTimeout(stage) }
            return result
        } catch {
            timer.cancel()
            if timedOut { throw GatewayClientError.stageTimeout(stage) }
            throw error
        }
    }

    private func installAudioSessionObservers() {
        let center = NotificationCenter.default
        audioObservers.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification, object: AVAudioSession.sharedInstance(), queue: .main
        ) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .began else { return }
            Task { @MainActor in self?.interrupt() }
        })
        audioObservers.append(center.addObserver(
            forName: AVAudioSession.routeChangeNotification, object: AVAudioSession.sharedInstance(), queue: .main
        ) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt else { return }
            let reason = AVAudioSession.RouteChangeReason(rawValue: raw)
            if reason == .oldDeviceUnavailable || reason == .noSuitableRouteForCategory {
                Task { @MainActor in self?.interrupt() }
            }
        })
    }

    private func stopVideoObservers() {
        if let observer = videoItemObserver {
            NotificationCenter.default.removeObserver(observer)
            videoItemObserver = nil
        }
        if let observer = videoTimeObserver, let player = speechVideoPlayer {
            player.removeTimeObserver(observer)
        }
        videoTimeObserver = nil
    }

    private func removeQueuedVideoFiles() {
        for url in videoItemFiles.values { try? FileManager.default.removeItem(at: url) }
        videoItemFiles.removeAll()
        videoItemByteCounts.removeAll()
        queuedVideoBytes = 0
        videoFallbackAudio.removeAll()
        videoStatusObservations.removeAll()
    }

    private func installVideoEndObserver(for turnID: UInt64) {
        guard videoItemObserver == nil else { return }
        videoItemObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let item = note.object as? AVPlayerItem else { return }
            Task { @MainActor in self?.handleVideoItemEnded(item, turnID: turnID) }
        }
    }

    private func installVideoClock(for queue: AVQueuePlayer, turnID: UInt64) {
        guard videoTimeObserver == nil else { return }
        videoTimeObserver = queue.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.025, preferredTimescale: 600), queue: .main
        ) { [weak self] time in
            Task { @MainActor [weak self] in
                guard let self, self.operationGate.accepts(turnID), time.seconds.isFinite else { return }
                let absoluteMs = self.videoPlaybackOffsetMs + time.seconds * 1_000
                self.activeSpanIndex = PhonemeTimeline.activeIndex(in: self.spans, at: absoluteMs)
                if self.speechVideoPlayer?.timeControlStatus == .playing {
                    self.markLatency(.audibleStart, turnID: turnID)
                }
            }
        }
    }

    private func enqueueSpeechVideo(_ clip: SpeechVideoClip, turnID: UInt64) throws {
        guard operationGate.accepts(turnID), clip.engine == "kokoro", clip.voice == "af_heart",
              clip.videoMimeType.lowercased() == "video/mp4",
              let data = Data(base64Encoded: clip.videoBase64), !data.isEmpty else {
            throw GatewayClientError.unverifiedSpeechVoice
        }
        let cues = try PhonemeTimeline.validate(clip.spans ?? [], durationMs: clip.durationMs)
        let audioSession = AVAudioSession.sharedInstance()
        try audioSession.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetooth])
        try audioSession.setActive(true)
        guard AvatarVideoBudget.canQueue(
            clipCount: videoItemFiles.count,
            queuedBytes: queuedVideoBytes,
            newClipBytes: data.count
        ) else {
            throw GatewayClientError.stageTimeout("video queue memory budget")
        }
        let url = try ProtectedLocalStore.shared.writeTemporaryFile(data, fileName: "chyren-speech-\(UUID().uuidString).mp4")
        guard let audioData = Data(base64Encoded: clip.audioBase64), !audioData.isEmpty else {
            try? FileManager.default.removeItem(at: url)
            throw GatewayClientError.invalidAudio
        }
        let item = AVPlayerItem(url: url)
        let itemID = ObjectIdentifier(item)
        videoFallbackAudio[itemID] = SpeechAudioSegment(data: audioData, spans: cues, durationMs: clip.durationMs)
        videoStatusObservations[itemID] = item.observe(\.status, options: [.initial, .new]) { [weak self] observedItem, _ in
            guard observedItem.status == .failed else { return }
            Task { @MainActor [weak self] in self?.handleVideoPlaybackFailure(observedItem, turnID: turnID) }
        }
        let queue = speechVideoPlayer ?? AVQueuePlayer()
        queue.actionAtItemEnd = .advance
        queue.insert(item, after: nil)
        videoItemFiles[itemID] = url
        videoItemByteCounts[itemID] = data.count
        queuedVideoBytes += data.count
        if !videoPlaybackDegraded {
            spans.append(contentsOf: cues.map { $0.offset(by: videoPlaybackOffsetMs) })
            videoPlaybackOffsetMs += clip.durationMs
        } else {
            spans = []
            activeSpanIndex = nil
        }
        speechVideoPlayer = queue
        if !videoPlaybackDegraded {
            forcePortraitFallback = false
            installVideoClock(for: queue, turnID: turnID)
        }
        installVideoEndObserver(for: turnID)
        queue.play()
        state = .speaking
        transitionVoice(to: .speaking)
        markLatency(.firstAudioChunk, turnID: turnID)
    }

    func markAvatarFirstFrame() {
        guard speechVideoPlayer != nil, !videoPlaybackDegraded else { return }
        markLatency(.avatarFirstFrame, turnID: activeOperationID)
    }

    private func handleVideoItemEnded(_ item: AVPlayerItem, turnID: UInt64) {
        let itemID = ObjectIdentifier(item)
        videoStatusObservations.removeValue(forKey: itemID)
        videoFallbackAudio.removeValue(forKey: itemID)
        if let url = videoItemFiles.removeValue(forKey: itemID) {
            try? FileManager.default.removeItem(at: url)
        }
        queuedVideoBytes = max(0, queuedVideoBytes - (videoItemByteCounts.removeValue(forKey: itemID) ?? 0))
        guard operationGate.accepts(turnID), let queue = speechVideoPlayer,
              queue.currentItem == nil, queue.items().isEmpty else { return }
        if let fallback = pendingAudioFallbackChunks {
            pendingAudioFallbackChunks = nil
            stopVideoObservers()
            queue.pause()
            speechVideoPlayer = nil
            forcePortraitFallback = true
            spans = []
            activeSpanIndex = nil
            speechQueue = []
            currentSpeechSegment = 0
            playbackOffsetMs = 0
            speechSynthesisFinished = false
            state = .thinking
            transitionVoice(to: .thinking)
            speechSynthesisTask = Task { await self.synthesizeRemaining(fallback, operationID: turnID) }
        } else if videoSynthesisFinished {
            finishSpeech(expectedOperationID: turnID)
        } else {
            state = .thinking
            transitionVoice(to: .thinking)
        }
    }

    private func handleVideoPlaybackFailure(_ item: AVPlayerItem, turnID: UInt64) {
        let itemID = ObjectIdentifier(item)
        guard operationGate.accepts(turnID),
              let fallback = videoFallbackAudio.removeValue(forKey: itemID),
              let queue = speechVideoPlayer else { return }
        forcePortraitFallback = true
        videoPlaybackDegraded = true
        spans = []
        activeSpanIndex = nil
        voiceLogger.error("turn=\(turnID, privacy: .public) stage=video_decode_failed; same_audio_portrait_fallback=true")
        videoStatusObservations.removeValue(forKey: itemID)
        if let url = videoItemFiles.removeValue(forKey: itemID) {
            try? FileManager.default.removeItem(at: url)
        }
        queuedVideoBytes = max(0, queuedVideoBytes - (videoItemByteCounts.removeValue(forKey: itemID) ?? 0))
        queue.pause()
        if queue.currentItem === item { queue.advanceToNextItem() }

        do {
            let audioPlayer = try AVAudioPlayer(data: fallback.data)
            audioPlayer.delegate = self
            audioPlayer.prepareToPlay()
            player = audioPlayer
            resumingVideoAfterAudioFallback = true
            spans = []
            activeSpanIndex = nil
            guard audioPlayer.play() else {
                throw GatewayClientError.invalidAudio
            }
            state = .speaking
            transitionVoice(to: .speaking)
        } catch {
            resumingVideoAfterAudioFallback = false
            errorMessage = "Lip-sync video and its paired audio fallback could not play. The canonical portrait is shown."
            queue.pause()
            queue.removeAllItems()
            speechVideoPlayer = nil
            removeQueuedVideoFiles()
            state = .offline
            transitionVoice(to: .error)
        }
    }

    private func synthesizeRemainingVideos(_ chunks: [String], operationID: UInt64) async {
        guard operationGate.accepts(operationID), activeSpeechOperationID == operationID else { return }
        for (index, chunk) in chunks.enumerated() {
            do {
                try Task.checkCancellation()
                if shouldDegradeVideoForDeviceState || videoPlaybackDegraded {
                    throw GatewayClientError.stageTimeout("thermal/low-power video degradation")
                }
                let clip = try await withStageTimeout(seconds: VoiceStageDeadline.videoChunk.seconds, stage: "lip-sync video render") {
                    try await self.gateway.speakVideo(chunk, voice: "af_heart")
                }
                try Task.checkCancellation()
                guard operationGate.accepts(operationID), activeSpeechOperationID == operationID else { return }
                if shouldDegradeVideoForDeviceState || videoPlaybackDegraded {
                    throw GatewayClientError.stageTimeout("thermal/low-power video degradation")
                }
                try enqueueSpeechVideo(clip, turnID: operationID)
                let spoken = clip.text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !spoken.isEmpty { captionText += " " + spoken }
            } catch is CancellationError {
                return
            } catch {
                guard operationGate.accepts(operationID), activeSpeechOperationID == operationID else { return }
                voiceLogger.error("turn=\(operationID, privacy: .public) stage=video_prefetch_failed; audio_fallback=true")
                if shouldDegradeVideoForDeviceState {
                    forcePortraitFallback = true
                    videoPlaybackDegraded = true
                    captionText += " Low Power Mode or thermal pressure: switching to a still portrait and audio."
                } else {
                    captionText += " Lip-sync is taking too long. The current clip will finish, then the rest will continue with a still portrait and audio."
                }
                pendingAudioFallbackChunks = Array(chunks.dropFirst(index))
                videoSynthesisFinished = true
                if speechVideoPlayer?.currentItem == nil && speechVideoPlayer?.items().isEmpty != false {
                    if let queue = speechVideoPlayer {
                        stopVideoObservers()
                        queue.pause()
                        speechVideoPlayer = nil
                    }
                    forcePortraitFallback = true
                    speechSynthesisTask = Task { await self.synthesizeRemaining(pendingAudioFallbackChunks ?? [], operationID: operationID) }
                    pendingAudioFallbackChunks = nil
                }
                return
            }
        }
        videoSynthesisFinished = true
        if speechVideoPlayer?.currentItem == nil && speechVideoPlayer?.items().isEmpty != false {
            finishSpeech(expectedOperationID: operationID)
        }
    }

    private func speak(_ text: String, operationID: UInt64) async {
        guard !Task.isCancelled, operationGate.accepts(operationID) else { return }
        speechSynthesisTask?.cancel()
        videoSynthesisTask?.cancel()
        speechSynthesisTask = nil
        videoSynthesisTask = nil
        activeSpeechOperationID = operationID
        state = .thinking
        transitionVoice(to: .thinking)
        captionText = "Preparing Chyren's voice…"
        spans = []
        activeSpanIndex = nil
        speechQueue = []
        currentSpeechSegment = 0
        playbackOffsetMs = 0
        videoPlaybackOffsetMs = 0
        speechSynthesisFinished = false
        videoSynthesisFinished = false
        pendingAudioFallbackChunks = nil
        forcePortraitFallback = false
        videoPlaybackDegraded = false
        resumingVideoAfterAudioFallback = false

        let videoChunks = SpeechTextChunker.split(text, maximumUTF16: 100, firstChunkMaximumUTF16: 32)
        guard let firstVideoChunk = videoChunks.first else {
            errorMessage = GatewayClientError.emptyAnswer.localizedDescription
            transitionVoice(to: .error)
            return
        }

        do {
            if shouldDegradeVideoForDeviceState {
                throw GatewayClientError.stageTimeout("Low Power Mode / thermal video degradation")
            }
            let firstVideo = try await withStageTimeout(seconds: VoiceStageDeadline.firstVideo.seconds, stage: "first lip-sync video") {
                try await self.gateway.speakVideo(firstVideoChunk, voice: "af_heart")
            }
            try Task.checkCancellation()
            guard operationGate.accepts(operationID), activeSpeechOperationID == operationID else { return }
            try enqueueSpeechVideo(firstVideo, turnID: operationID)
            captionText = firstVideo.text.isEmpty ? firstVideoChunk : firstVideo.text
            videoSynthesisFinished = videoChunks.count == 1
            if videoChunks.count > 1 {
                videoSynthesisTask = Task { await self.synthesizeRemainingVideos(Array(videoChunks.dropFirst()), operationID: operationID) }
            }
            return
        } catch is CancellationError {
            guard operationGate.accepts(operationID) else { return }
            finishSpeech(expectedOperationID: operationID)
            return
        } catch {
            guard operationGate.accepts(operationID), activeSpeechOperationID == operationID else { return }
            forcePortraitFallback = true
            if shouldDegradeVideoForDeviceState { videoPlaybackDegraded = true }
            voiceLogger.error("turn=\(operationID, privacy: .public) stage=video_first_chunk_failed; audio_only_fallback=true")
            captionText = shouldDegradeVideoForDeviceState
                ? "Low Power Mode or thermal pressure: using Kokoro audio with the canonical still portrait."
                : "Lip-sync video unavailable or too slow. Using Kokoro audio with a still canonical portrait."
        }

        do {
            let chunks = SpeechTextChunker.split(text)
            guard let firstChunk = chunks.first else { throw GatewayClientError.emptyAnswer }
            let firstClip = try await withStageTimeout(seconds: VoiceStageDeadline.firstAudio.seconds, stage: "first speech audio") {
                try await self.gateway.speak(firstChunk)
            }
            try Task.checkCancellation()
            guard operationGate.accepts(operationID), activeSpeechOperationID == operationID else { return }
            guard let firstAudio = Data(base64Encoded: firstClip.audioBase64) else { throw GatewayClientError.invalidAudio }

            let validCues: [SpeechSpan]
            do {
                validCues = try PhonemeTimeline.validate(firstClip.spans, durationMs: firstClip.durationMs)
            } catch {
                validCues = []
                forcePortraitFallback = true
                voiceLogger.error("turn=\(operationID, privacy: .public) stage=cue_graph_invalid; portrait_fallback=true")
            }
            speechQueue.append(SpeechAudioSegment(data: firstAudio, spans: validCues, durationMs: firstClip.durationMs))
            if firstClip.voice != "af_heart" {
                captionText = "Voice identity not attested. The avatar will remain still. \(firstClip.text.isEmpty ? firstChunk : firstClip.text)"
            } else {
                captionText = "Using the canonical still portrait while Kokoro audio plays. \(firstClip.text.isEmpty ? firstChunk : firstClip.text)"
            }
            markLatency(.firstAudioChunk, turnID: operationID)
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
            guard operationGate.accepts(operationID) else { return }
            finishSpeech(expectedOperationID: operationID)
        } catch {
            guard operationGate.accepts(operationID) else { return }
            errorMessage = error.localizedDescription
            finishSpeech(expectedOperationID: operationID)
            transitionVoice(to: .error)
            state = .offline
        }
    }

    private func synthesizeRemaining(_ chunks: [String], operationID: UInt64) async {
        guard operationGate.accepts(operationID), activeSpeechOperationID == operationID else { return }
        do {
            for chunk in chunks {
                try Task.checkCancellation()
                let clip = try await withStageTimeout(seconds: VoiceStageDeadline.audioChunk.seconds, stage: "speech synthesis") {
                    try await self.gateway.speak(chunk)
                }
                try Task.checkCancellation()
                guard operationGate.accepts(operationID), activeSpeechOperationID == operationID else { return }
                guard let audio = Data(base64Encoded: clip.audioBase64) else {
                    throw GatewayClientError.invalidAudio
                }
                let cues = (try? PhonemeTimeline.validate(clip.spans, durationMs: clip.durationMs)) ?? []
                speechQueue.append(SpeechAudioSegment(data: audio, spans: cues, durationMs: clip.durationMs))
                let spoken = clip.text.isEmpty ? chunk : clip.text
                if !spoken.isEmpty {
                    captionText = captionText.isEmpty ? spoken : captionText + " " + spoken
                }
                if player == nil {
                    try startNextSpeechSegment()
                    ensurePlaybackTimer()
                }
            }
            guard operationGate.accepts(operationID), activeSpeechOperationID == operationID else { return }
            speechSynthesisFinished = true
            speechSynthesisTask = nil
            if player == nil && currentSpeechSegment >= speechQueue.count {
                finishSpeech(expectedOperationID: operationID)
            }
        } catch is CancellationError {
            guard operationGate.accepts(operationID) else { return }
            finishSpeech(expectedOperationID: operationID)
        } catch {
            guard activeOperationID == operationID else { return }
            errorMessage = error.localizedDescription
            finishSpeech(expectedOperationID: operationID)
            transitionVoice(to: .error)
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
                transitionVoice(to: .thinking)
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
        transitionVoice(to: .speaking)
        markLatency(.firstAudioChunk, turnID: activeOperationID)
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
                if currentPlayer.isPlaying && currentPlayer.currentTime > 0 {
                    self.markLatency(.audibleStart, turnID: self.activeOperationID)
                }
            }
        }
    }

    private func finishSpeech(expectedOperationID: UInt64? = nil) {
        if let expectedOperationID, !operationGate.accepts(expectedOperationID) { return }
        playbackTimer?.invalidate()
        playbackTimer = nil
        player?.stop()
        player = nil
        if let queue = speechVideoPlayer {
            stopVideoObservers()
            queue.pause()
            queue.removeAllItems()
        }
        speechVideoPlayer = nil
        resumingVideoAfterAudioFallback = false
        removeQueuedVideoFiles()
        videoSynthesisTask?.cancel()
        videoSynthesisTask = nil
        videoSynthesisFinished = false
        pendingAudioFallbackChunks = nil
        videoPlaybackOffsetMs = 0
        speechQueue = []
        currentSpeechSegment = 0
        playbackOffsetMs = 0
        speechSynthesisFinished = true
        speechSynthesisTask = nil
        activeSpeechOperationID = nil
        activeSpanIndex = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        state = gatewayConnected ? .paused : .offline
        transitionVoice(to: .idle)
    }

    func interrupt() {
        pushToTalkHeld = false
        operationGate.invalidate()
        activeSpeechOperationID = nil
        transitionVoice(to: .interrupted)
        videoSynthesisTask?.cancel()
        videoSynthesisTask = nil
        resumingVideoAfterAudioFallback = false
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
        if let queue = speechVideoPlayer {
            stopVideoObservers()
            queue.pause()
            queue.removeAllItems()
        }
        speechVideoPlayer = nil
        resumingVideoAfterAudioFallback = false
        removeQueuedVideoFiles()
        videoSynthesisFinished = false
        pendingAudioFallbackChunks = nil
        videoPlaybackOffsetMs = 0
        forcePortraitFallback = true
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
        guard LocalMemoryConsentPolicy.apply(newValue: enabled, deleteExisting: { memoryStore.deleteAll() }) else {
            memoryEnabled = false
            UserDefaults.standard.set(false, forKey: "chyren.memory.enabled")
            DispatchQueue.main.async {
                self.errorMessage = "Memory is off for new saves, but Chyren could not verify deletion of the existing protected memory file. Retry or use Delete ALL local Chyren data."
                self.captionText = "Memory deletion is incomplete."
            }
            return
        }
        memoryEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: "chyren.memory.enabled")
        let confirmation = enabled
            ? "Local memory is on. Only notes you explicitly save will be stored on this iPhone."
            : "Local memory is off. All saved memory entries were deleted from this iPhone."
        DispatchQueue.main.async {
            self.errorMessage = nil
            self.captionText = confirmation
        }
    }

    func saveLastAssistantToMemory() {
        guard memoryEnabled else {
            errorMessage = "Enable local memory in Privacy & Permissions before saving."
            return
        }
        guard !lastAssistantText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        guard memoryStore.add(title: "", content: lastAssistantText, sourceConversationID: activeConversationID) != nil else {
            errorMessage = "The memory note could not be saved to protected local storage."
            captionText = "Memory save failed; no saved entry was created."
            return
        }
        errorMessage = nil
        captionText = "Saved to your local memory ledger."
    }

    @discardableResult
    func saveMemoryEntry(title: String, content: String, editingID: String? = nil) -> Bool {
        guard memoryEnabled else {
            errorMessage = "Enable local memory in Privacy & Permissions before saving."
            return false
        }
        let saved: Bool
        if let editingID {
            saved = memoryStore.update(id: editingID, title: title, content: content)
        } else {
            saved = memoryStore.add(title: title, content: content, sourceConversationID: conversations.activeConversationID) != nil
        }
        guard saved else {
            errorMessage = "The memory entry could not be saved to protected local storage."
            captionText = "Memory save failed; the prior saved entry was kept."
            return false
        }
        errorMessage = nil
        captionText = "Saved to your local memory ledger."
        return true
    }

    @discardableResult
    func deleteMemoryEntry(id: String) -> Bool {
        guard memoryStore.delete(id: id) else {
            errorMessage = "Chyren could not verify deletion of that protected memory entry."
            return false
        }
        errorMessage = nil
        return true
    }

    func deleteSavedMemory() {
        guard memoryStore.deleteAll() else {
            errorMessage = "Chyren could not verify deletion of the protected memory file."
            captionText = "Memory deletion is incomplete; retry or use Delete ALL local Chyren data."
            return
        }
        errorMessage = nil
        captionText = "Saved memory has been cleared from this device."
    }

    func deleteChatHistory() {
        interrupt()
        let historyRemoved = conversations.deleteAll()
        let outboxRemoved = outboxStore.clear()
        syncOutboxCount()
        lastUserText = ""
        lastAssistantText = ""
        guard historyRemoved && outboxRemoved else {
            errorMessage = "Chyren could not verify removal of protected chat history and/or outbox. The gateway ledger is unchanged."
            captionText = "Local deletion is incomplete; retry before sharing this device."
            return
        }
        errorMessage = nil
        captionText = "Local chat history and unsent messages have been cleared from this device. The gateway ledger is unchanged."
    }

    func enqueueSafetyReport(message: ConversationMessage, conversationID: String, category: String, details: String) {
        guard safetyStore.enqueueReport(
            conversationID: conversationID,
            messageID: message.id.uuidString,
            message: message.text,
            category: category,
            details: details
        ) else {
            errorMessage = "The report draft could not be saved to protected local storage. It was not sent to the gateway."
            captionText = "Report was not saved or submitted."
            return
        }
        errorMessage = nil
        captionText = "Report saved locally. It has NOT been sent to the gateway; the reporting endpoint is not connected."
    }

    func deleteLocalReportDraft(id: String) {
        guard safetyStore.removeReport(id: id) else {
            errorMessage = "The local report draft could not be deleted from protected storage."
            return
        }
        errorMessage = nil
        captionText = "The local report draft was deleted. No server report had been submitted."
    }

    func blockConversationLocally(_ conversationID: String) {
        interrupt()
        guard safetyStore.blockConversation(conversationID) else {
            errorMessage = "The local block could not be saved to protected storage. The conversation is NOT blocked."
            captionText = "Block was not saved."
            return
        }
        let queuedRemoved = outboxStore.removeAll(for: conversationID)
        syncOutboxCount()
        errorMessage = queuedRemoved ? nil : "The local block is active, but queued messages could not be removed. They will be skipped by the retry process."
        captionText = queuedRemoved
            ? "This conversation is blocked on this iPhone only. Unsent messages for it were deleted. A request already sent may still be processed; no server-side user block was created."
            : "This conversation is blocked locally. Some queued items remain protected on this phone and will not be sent while the block remains active."
    }

    func unblockConversationLocally(_ conversationID: String) {
        guard safetyStore.unblockConversation(conversationID) else {
            errorMessage = "The local block could not be removed from protected storage."
            return
        }
        errorMessage = nil
        captionText = "Local conversation block removed."
    }

    func deleteAllLocalData() {
        interrupt()
        let historyRemoved = conversations.deleteAll()
        let memoryRemoved = memoryStore.deleteAll()
        let outboxRemoved = outboxStore.clear()
        let safetyRemoved = safetyStore.clear()
        let tokenRemoved = gateway.forgetDevice()
        outboxReconnectTask?.cancel()
        outboxReconnectTask = nil
        gatewayConnected = false
        gatewayLabel = "Not paired"
        pendingOutboxCount = 0
        memoryEnabled = false
        UserDefaults.standard.set(false, forKey: "chyren.memory.enabled")
        UserDefaults.standard.set(false, forKey: "chyren.biometric-lock.enabled")
        UserDefaults.standard.set(false, forKey: "chyren.ai-disclosure-seen.v1")

        var transientRemovalSucceeded = false
        do {
            _ = try ChyrenLocalDataPurger.purge(
                fileStore: .shared,
                temporaryDirectory: FileManager.default.temporaryDirectory,
                clearCaches: { URLCache.shared.removeAllCachedResponses() }
            )
            transientRemovalSucceeded = true
        } catch {
            errorMessage = "The local-data purge could not remove every protected file: \(error.localizedDescription)"
        }

        lastUserText = ""
        lastAssistantText = ""
        state = .offline
        guard historyRemoved && memoryRemoved && outboxRemoved && safetyRemoved && tokenRemoved && transientRemovalSucceeded else {
            if errorMessage == nil {
                errorMessage = "Chyren could not verify deletion of every local store or the paired Keychain token."
            }
            captionText = "Local deletion is incomplete. Do not assume all Chyren data was removed from this iPhone; retry and inspect device storage. The gateway's server-side ledger was not deleted."
            return
        }
        errorMessage = nil
        captionText = "All Chyren local data was removed from this iPhone, including the local paired token. The gateway's server-side ledger and token were NOT deleted or revoked."
    }

    func exportDataURL() -> URL? {
        try? conversations.exportURL(
            memoryEntries: memoryStore.entries,
            pendingOutbox: outboxStore.pending,
            safetyReports: safetyStore.pendingReports,
            blockedConversationIDs: Array(safetyStore.blockedConversationIDs)
        )
    }

    func exportTextURL() -> URL? {
        try? conversations.exportTextURL(
            memoryEntries: memoryStore.entries,
            pendingOutbox: outboxStore.pending,
            safetyReports: safetyStore.pendingReports
        )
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
        microphonePermission = AVAudioApplication.shared.recordPermission
    }

    func requestMicrophoneAccess() async -> Bool {
        let granted = await requestMicrophonePermission()
        microphonePermission = granted ? .granted : .denied
        return granted
    }

    private func requestMicrophonePermission() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }

    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        let recorderID = ObjectIdentifier(recorder)
        let successfully = flag

        Task { @MainActor [weak self, recorderID, successfully] in
            self?.handleAudioRecorderDidFinishRecording(
                recorderID: recorderID,
                successfully: successfully
            )
        }
    }

    private func handleAudioRecorderDidFinishRecording(
        recorderID: ObjectIdentifier,
        successfully flag: Bool
    ) {
        let currentRecorderID = recorder.map { ObjectIdentifier($0) }
        guard AudioDelegateCompletionGuard.shouldHandleRecorder(
            completedRecorderID: recorderID,
            currentRecorderID: currentRecorderID,
            isRecording: isRecording
        ) else { return }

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
            transitionVoice(to: .error)
            state = .offline
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let playerID = ObjectIdentifier(player)
        let playerDuration = player.duration
        let successfully = flag

        Task { @MainActor [weak self, playerID, playerDuration, successfully] in
            self?.handleAudioPlayerDidFinishPlaying(
                playerID: playerID,
                duration: playerDuration,
                successfully: successfully
            )
        }
    }

    private func handleAudioPlayerDidFinishPlaying(
        playerID: ObjectIdentifier,
        duration: Double,
        successfully flag: Bool
    ) {
        let currentPlayerID = player.map { ObjectIdentifier($0) }
        guard AudioDelegateCompletionGuard.shouldHandlePlayer(
            completedPlayerID: playerID,
            currentPlayerID: currentPlayerID,
            completionOperationID: activeSpeechOperationID,
            currentOperationID: activeOperationID
        ) else { return }

        if resumingVideoAfterAudioFallback {
            resumingVideoAfterAudioFallback = false
            self.player = nil
            if let queue = speechVideoPlayer, queue.currentItem != nil || !queue.items().isEmpty {
                queue.play()
                state = .speaking
                transitionVoice(to: .speaking)
            } else if videoSynthesisFinished {
                finishSpeech(expectedOperationID: activeOperationID)
            } else {
                state = .thinking
                transitionVoice(to: .thinking)
            }
            return
        }
        guard flag else {
            errorMessage = "Chyren's audio playback stopped unexpectedly."
            finishSpeech(expectedOperationID: activeOperationID)
            transitionVoice(to: .error)
            state = .offline
            return
        }
        let fallbackDuration = speechQueue.indices.contains(currentSpeechSegment)
            ? speechQueue[currentSpeechSegment].durationMs
            : 0
        playbackOffsetMs += duration > 0 ? duration * 1000 : fallbackDuration
        currentSpeechSegment += 1
        self.player = nil
        do {
            try startNextSpeechSegment()
        } catch {
            errorMessage = error.localizedDescription
            finishSpeech()
            transitionVoice(to: .error)
            state = .offline
        }
    }
}
