import SwiftUI

struct AvatarView: View {
    @EnvironmentObject private var model: ChyrenModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selectedMemoryEntry: LocalMemoryEntry?
    @State private var pendingChatPrompt: String?

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                ChyrenTheme.void.ignoresSafeArea()
                AvatarVideoView()
                    .ignoresSafeArea()
                    .overlay {
                        LinearGradient(
                            stops: [
                                .init(color: .black.opacity(0.58), location: 0),
                                .init(color: .clear, location: 0.24),
                                .init(color: .clear, location: 0.52),
                                .init(color: ChyrenTheme.void.opacity(0.76), location: 0.76),
                                .init(color: ChyrenTheme.void, location: 1)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }
                    .onTapGesture { model.interrupt() }

                VStack(spacing: 14) {
                    header
                        .padding(.horizontal, 22)
                        .padding(.top, 8)

                    Spacer(minLength: dynamicTypeSize.isAccessibilitySize ? 8 : geometry.size.height * 0.28)

                    captionRail
                        .padding(.horizontal, 18)

                    if model.state == .speaking {
                        PhonemeTimelineView(spans: model.spans, activeIndex: model.activeSpanIndex)
                            .padding(.horizontal, 18)
                            .transition(.opacity)
                    }

                    if let error = model.errorMessage {
                        VStack(spacing: 8) {
                            HStack(spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(ChyrenTheme.danger)
                                Text(error)
                                    .font(.custom("Geist", size: 12, relativeTo: .footnote))
                                    .foregroundStyle(ChyrenTheme.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            if model.microphonePermission == .denied {
                                Button("Open Privacy & Permissions") { model.activeSheet = .privacy }
                                    .font(.caption.weight(.semibold))
                            }
                            if model.pendingOutboxCount > 0 {
                                Button("View outbox · \(model.pendingOutboxCount) waiting") { model.activeSheet = .outbox }
                                    .font(.caption.weight(.semibold))
                            }
                            if !model.gateway.isPaired {
                                Button("Pair device") { model.activeSheet = .settings }
                                    .font(.caption.weight(.semibold))
                            } else if !model.gatewayConnected {
                                Button("Retry connection") { Task { await model.refreshConnection() } }
                                    .font(.caption.weight(.semibold))
                            }
                            Button("Type instead") { model.activeSheet = .typed }
                                .font(.caption.weight(.semibold))
                        }
                        .padding(.horizontal, 20)
                    } else if model.state == .offline {
                        VStack(spacing: 8) {
                            Text(model.gatewayLabel)
                                .font(.caption)
                                .foregroundStyle(ChyrenTheme.muted)
                            HStack(spacing: 16) {
                                if model.gateway.isPaired {
                                    Button("Retry connection") {
                                        Task { await model.refreshConnection() }
                                    }
                                } else {
                                    Button("Pair device") { model.activeSheet = .settings }
                                }
                                Button("Type instead") { model.activeSheet = .typed }
                                if model.pendingOutboxCount > 0 {
                                    Button("Outbox · \(model.pendingOutboxCount)") { model.activeSheet = .outbox }
                                        .foregroundStyle(ChyrenTheme.warning)
                                }
                            }
                            .font(.caption.weight(.semibold))
                        }
                    }

                    controls
                        .padding(.horizontal, 20)
                    navigation
                        .padding(.horizontal, 24)
                        .padding(.bottom, 10)
                }
                .padding(.top, 8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .simultaneousGesture(
                DragGesture(minimumDistance: 50)
                    .onEnded { value in
                        if value.translation.height < -75 {
                            model.activeSheet = .typed
                        } else if value.translation.height > 90 {
                            model.activeSheet = nil
                            model.interrupt()
                        }
                    }
            )
        }
        .sheet(item: $model.activeSheet) { sheet in
            switch sheet {
            case .menu:
                MenuSheet(
                    onChat: { model.activeSheet = .chatHome },
                    onMemory: { model.activeSheet = .memory },
                    onCrew: { model.activeSheet = .crew },
                    onPortal: { model.activeSheet = .portal },
                    onPrivacy: { model.activeSheet = .privacy },
                    onSettings: { model.activeSheet = .settings },
                    pendingOutboxCount: model.pendingOutboxCount,
                    onOutbox: { model.activeSheet = .outbox }
                )
            case .chatHome:
                ChatHomeSheet(
                    model: model,
                    conversations: model.conversations,
                    onOpenChat: { prompt in
                        pendingChatPrompt = prompt
                        model.activeSheet = .typed
                    }
                )
            case .memory:
                MemorySheet(
                    memoryStore: model.memoryStore,
                    conversations: model.conversations,
                    outboxStore: model.outboxStore,
                    safetyStore: model.safetyStore,
                    memoryEnabled: model.memoryEnabled,
                    onAddMemory: { selectedMemoryEntry = nil; model.activeSheet = .ledgerEntry },
                    onOpenEntry: { entry in selectedMemoryEntry = entry; model.activeSheet = .ledgerEntry },
                    onOpenChat: { model.activeSheet = .chatHome },
                    onOpenPrivacy: { model.activeSheet = .privacy },
                    onDeleteAll: model.deleteSavedMemory
                )
            case .ledgerEntry:
                LedgerEntrySheet(
                    entry: selectedMemoryEntry,
                    memoryEnabled: model.memoryEnabled,
                    onSave: { title, content in
                        model.saveMemoryEntry(title: title, content: content, editingID: selectedMemoryEntry?.id)
                    },
                    onDelete: {
                        guard let entry = selectedMemoryEntry else { return false }
                        let deleted = model.deleteMemoryEntry(id: entry.id)
                        return deleted
                    },
                    onReturnToLedger: { model.activeSheet = .memory }
                )
            case .crew:
                CrewSheet()
            case .portal:
                PortalSheet(
                    model: model,
                    onOpenChat: { model.activeSheet = .chatHome },
                    onOpenMemory: { model.activeSheet = .memory },
                    onOpenCrew: { model.activeSheet = .crew }
                )
            case .privacy:
                PrivacyPermissionsSheet(model: model)
            case .outbox:
                OutboxSheet(model: model)
            case .settings:
                SettingsSheet(model: model)
            case .typed:
                TypedChatSheet(model: model, initialPrompt: pendingChatPrompt, onDismiss: { pendingChatPrompt = nil })
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Eyebrow(text: "SOVEREIGN COMPANION", color: ChyrenTheme.gold)
                Text("Chyren")
                    .font(.custom("Archivo", size: 27, relativeTo: .title2))
                    .foregroundStyle(ChyrenTheme.ink)
            }
            Spacer()
            HStack(spacing: 8) {
                HStack(spacing: 7) {
                    Circle()
                        .fill(ChyrenTheme.stateColor(model.state))
                        .frame(width: 7, height: 7)
                    Text(model.stateLabel)
                        .font(.custom("Geist", size: 10, relativeTo: .caption))
                        .tracking(1.3)
                        .foregroundStyle(ChyrenTheme.stateColor(model.state))
                    if model.state == .listening {
                        Image(systemName: "mic.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(ChyrenTheme.cyan)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(ChyrenTheme.surface, in: Capsule())
                .overlay(Capsule().stroke(ChyrenTheme.line, lineWidth: 1))
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Chyren status: \(model.stateLabel)")

                Button {
                    model.activeSheet = .menu
                } label: {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(ChyrenTheme.ink)
                        .padding(10)
                        .background(ChyrenTheme.surface, in: Circle())
                        .overlay(Circle().stroke(ChyrenTheme.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open Chyren menu")
                if model.isBusy || model.isRecording {
                    Button(action: model.interrupt) {
                        Image(systemName: "stop.circle.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(ChyrenTheme.gold)
                            .padding(9)
                            .background(ChyrenTheme.surface, in: Circle())
                            .overlay(Circle().stroke(ChyrenTheme.line, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Interrupt Chyren")
                    .accessibilityHint("Stops current speech or cancels the active turn.")
                }
            }
        }
    }

    private var captionRail: some View {
        SurfacePanel {
            VStack(alignment: .leading, spacing: 8) {
                Eyebrow(text: "LIVE CAPTIONS", color: model.state == .listening ? ChyrenTheme.cyan : ChyrenTheme.gold)
                Text(model.captionText)
                    .font(.custom("Geist", size: 14, relativeTo: .body))
                    .foregroundStyle(ChyrenTheme.ink)
                    .lineLimit(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityLabel("Current conversation caption: \(model.captionText)")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    private var controls: some View {
        VStack(spacing: 8) {
            Text(model.isRecording ? "MICROPHONE LIVE · RELEASE TO SEND" : "PRESS AND HOLD TO SPEAK")
                .font(.custom("Geist", size: 10, relativeTo: .caption))
                .tracking(1.3)
                .foregroundStyle(model.isRecording ? ChyrenTheme.cyan : ChyrenTheme.muted)
            Text(model.isRecording ? "Listening…" : "Your voice is processed by the paired Chyren gateway.")
                .font(.custom("Geist", size: 11, relativeTo: .caption))
                .foregroundStyle(ChyrenTheme.muted)
                .lineLimit(1)
            if model.voiceTurnPhase == .listening || model.voiceTurnPhase == .thinking || model.voiceTurnPhase == .speaking {
                Button {
                    model.interrupt()
                } label: {
                    Label("INTERRUPT", systemImage: "stop.fill")
                        .font(.custom("Geist", size: 10, relativeTo: .caption).weight(.bold))
                        .tracking(1.1)
                        .foregroundStyle(ChyrenTheme.ink)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(ChyrenTheme.surface, in: Capsule())
                        .overlay(Capsule().stroke(ChyrenTheme.line, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Interrupt Chyren and stop audio immediately")
            }
            Text(model.isRecording ? "RELEASE TO SEND" : "HOLD TO SPEAK")
                .font(.custom("Geist", size: 12, relativeTo: .caption).weight(.bold))
                .tracking(1.5)
                .foregroundStyle(ChyrenTheme.void)
                .frame(width: 190, height: 46)
                .background(model.isRecording ? ChyrenTheme.cyan : ChyrenTheme.gold, in: Capsule())
                .contentShape(Capsule())
                .gesture(
                    LongPressGesture(minimumDuration: 0.28)
                        .onChanged { pressing in
                            if pressing { model.beginPushToTalk() }
                        }
                        .onEnded { _ in model.endPushToTalk() }
                )
                .accessibilityElement()
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(model.isRecording ? "Microphone live. Stop and send." : "Press and hold to speak.")
                .accessibilityHint("VoiceOver users can use the custom actions to start or stop a recording.")
                .accessibilityAction(named: Text("Start recording")) { model.beginPushToTalk() }
                .accessibilityAction(named: Text("Stop and send")) { model.endPushToTalk() }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 5)
    }

    private var navigation: some View {
        HStack {
            Spacer()
            Button {
                model.activeSheet = .typed
            } label: {
                Label("Type instead", systemImage: "keyboard")
                    .font(.custom("Geist", size: 12, relativeTo: .caption))
                    .foregroundStyle(ChyrenTheme.ink)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                    .background(ChyrenTheme.surface, in: Capsule())
                    .overlay(Capsule().stroke(ChyrenTheme.line, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens typed chat as an alternative to speaking.")
            Spacer()
        }
    }

}
