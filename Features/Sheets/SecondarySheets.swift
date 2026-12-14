import SwiftUI
import UIKit
import LocalAuthentication

struct MemorySheet: View {
    @ObservedObject var memoryStore: MemoryStore
    @ObservedObject var conversations: ConversationStore
    @ObservedObject var outboxStore: OutboxStore
    @ObservedObject var safetyStore: LocalSafetyStore
    @Environment(\.dismiss) private var dismiss
    let memoryEnabled: Bool
    let onAddMemory: () -> Void
    let onOpenEntry: (LocalMemoryEntry) -> Void
    let onOpenChat: () -> Void
    let onOpenPrivacy: () -> Void
    let onDeleteAll: () -> Void
    @State private var exportURL: URL?
    @State private var textExportURL: URL?
    @State private var showDeleteAll = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("This is a device-local ledger. Nothing is added automatically; save a reply or write a note when you choose.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    if memoryEnabled {
                        Button(action: onAddMemory) {
                            Label("Add a memory note", systemImage: "plus")
                        }
                    } else {
                        Button(action: onOpenPrivacy) {
                            Label("Enable local memory", systemImage: "lock.open")
                        }
                    }
                    Button(action: onOpenChat) {
                        Label("Open chat", systemImage: "text.bubble")
                    }
                    Button {
                        do {
                            exportURL = try conversations.exportURL(
                                memoryEntries: memoryStore.entries,
                                pendingOutbox: outboxStore.pending,
                                safetyReports: safetyStore.pendingReports,
                                blockedConversationIDs: Array(safetyStore.blockedConversationIDs)
                            )
                        } catch { exportURL = nil }
                    } label: {
                        Label("Prepare all-data JSON export", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        do {
                            textExportURL = try conversations.exportTextURL(
                                memoryEntries: memoryStore.entries,
                                pendingOutbox: outboxStore.pending,
                                safetyReports: safetyStore.pendingReports
                            )
                        } catch { textExportURL = nil }
                    } label: {
                        Label("Prepare readable text export", systemImage: "doc.text")
                    }
                    if let exportURL {
                        ShareLink(item: exportURL) {
                            Label("Share JSON export", systemImage: "doc.text")
                        }
                    }
                    if let textExportURL {
                        ShareLink(item: textExportURL) {
                            Label("Share text export", systemImage: "doc.plaintext")
                        }
                    }
                } header: {
                    Text("Local memory ledger")
                }

                Section("Saved entries · \(memoryStore.entries.count)") {
                    if memoryStore.entries.isEmpty {
                        ContentUnavailableView(
                            "No saved memories yet",
                            systemImage: "bookmark",
                            description: Text("Save an assistant reply or add a note. Chat history is stored separately.")
                        )
                    } else {
                        ForEach(memoryStore.entries) { entry in
                            Button {
                                onOpenEntry(entry)
                            } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(entry.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(2)
                                    Text(entry.content)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(3)
                                        .privacySensitive()
                                    Text(entry.createdAt.formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption2)
                                        .foregroundStyle(ChyrenTheme.muted)
                                }
                                .padding(.vertical, 5)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        .onDelete { offsets in
                            for index in offsets.sorted(by: >) {
                                memoryStore.delete(id: memoryStore.entries[index].id)
                            }
                        }
                    }
                }

                if !memoryStore.entries.isEmpty {
                    Section {
                        Button("Delete all saved memories", role: .destructive) {
                            showDeleteAll = true
                        }
                    } footer: {
                        Text("Saved entries have no automatic expiry. Turning memory off immediately deletes all saved entries on this iPhone. Deleting them does not delete chat history or the gateway's server-side ledger.")
                    }
                }
            }
            .navigationTitle("Memory & Ledger")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
            .confirmationDialog("Delete all saved memories?", isPresented: $showDeleteAll, titleVisibility: .visible) {
                Button("Delete saved memories", role: .destructive) { onDeleteAll() }
                Button("Cancel", role: .cancel) {}
            }
        }
    }
}

struct LedgerEntrySheet: View {
    let entry: LocalMemoryEntry?
    let memoryEnabled: Bool
    let onSave: (String, String) -> Bool
    let onDelete: () -> Bool
    let onReturnToLedger: () -> Void
    @State private var title: String
    @State private var content: String
    @State private var showDelete = false

    init(
        entry: LocalMemoryEntry?,
        memoryEnabled: Bool,
        onSave: @escaping (String, String) -> Bool,
        onDelete: @escaping () -> Bool,
        onReturnToLedger: @escaping () -> Void
    ) {
        self.entry = entry
        self.memoryEnabled = memoryEnabled
        self.onSave = onSave
        self.onDelete = onDelete
        self.onReturnToLedger = onReturnToLedger
        _title = State(initialValue: entry?.title ?? "")
        _content = State(initialValue: entry?.content ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Memory entry") {
                    TextField("Title", text: $title)
                    TextEditor(text: $content)
                        .accessibilityIdentifier("memory-content")
                        .frame(minHeight: 180)
                }
                Section("Storage") {
                    Label("Stored only on this device", systemImage: "iphone")
                    Text("This note is not sent to the Chyren gateway. You can export, edit, or delete it at any time.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    if let entry {
                        LabeledContent("Saved", value: entry.createdAt.formatted(date: .abbreviated, time: .shortened))
                        if let source = entry.sourceConversationID {
                            LabeledContent("Source", value: String(source.prefix(8)))
                        }
                        ShareLink(item: entry.content) {
                            Label("Share this entry", systemImage: "square.and.arrow.up")
                        }
                    }
                }
                if !memoryEnabled {
                    Section {
                        Text("Enable local memory in Privacy & Permissions before saving entries.")
                            .font(.footnote)
                            .foregroundStyle(ChyrenTheme.warning)
                    }
                }
                if entry != nil {
                    Section {
                        Button("Delete this entry", role: .destructive) { showDelete = true }
                    }
                }
            }
            .navigationTitle(entry == nil ? "Add memory" : "Memory entry")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel", action: onReturnToLedger)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") {
                        if onSave(title, content) { onReturnToLedger() }
                    }
                    .disabled(!memoryEnabled || content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .confirmationDialog("Delete this saved memory?", isPresented: $showDelete, titleVisibility: .visible) {
                Button("Delete entry", role: .destructive) {
                    if onDelete() { onReturnToLedger() }
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }
}

struct MenuSheet: View {
    let onChat: () -> Void
    let onMemory: () -> Void
    let onCrew: () -> Void
    let onPortal: () -> Void
    let onPrivacy: () -> Void
    let onSettings: () -> Void
    let pendingOutboxCount: Int
    let onOutbox: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Chyren") {
                    actionRow("Chat", subtitle: "Continue the current conversation", icon: "text.bubble", action: onChat)
                    actionRow("Memory & Ledger", subtitle: "Review only the notes you chose to save", icon: "bookmark", action: onMemory)
                }
                if pendingOutboxCount > 0 {
                    Section("Offline outbox") {
                        actionRow("\(pendingOutboxCount) messages waiting", subtitle: "Saved locally until the gateway reconnects", icon: "tray.full", action: onOutbox)
                    }
                }
                Section("Workspace") {
                    actionRow("Crew & Block", subtitle: "Project coordination and source workspace", icon: "person.3", action: onCrew)
                    actionRow("Chyren Portal", subtitle: "Open the existing web portal", icon: "square.grid.2x2", action: onPortal)
                }
                Section("Preferences") {
                    actionRow("Privacy & Permissions", subtitle: "Microphone access and local memory controls", icon: "hand.raised", action: onPrivacy)
                    actionRow("Settings", subtitle: "Gateway pairing, export and support", icon: "slider.horizontal.3", action: onSettings)
                }
            }
            .navigationTitle("Menu")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func actionRow(_ title: String, subtitle: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).foregroundStyle(.primary)
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: icon).foregroundStyle(ChyrenTheme.gold)
            }
            .padding(.vertical, 3)
        }
        .accessibilityIdentifier(title)
    }
}

struct PrivacyPermissionsSheet: View {
    @ObservedObject var model: ChyrenModel
    @ObservedObject private var memoryStore: MemoryStore
    @ObservedObject private var safetyStore: LocalSafetyStore
    @Environment(\.dismiss) private var dismiss

    init(model: ChyrenModel) {
        self.model = model
        self._memoryStore = ObservedObject(wrappedValue: model.memoryStore)
        self._safetyStore = ObservedObject(wrappedValue: model.safetyStore)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Microphone") {
                    LabeledContent("Permission", value: model.microphonePermissionLabel)
                    Button("Request microphone access") {
                        Task { _ = await model.requestMicrophoneAccess() }
                    }
                    if model.microphonePermission == .denied {
                        Button("Open iOS Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                    }
                    Text("Microphone access is requested only when you choose it or press and hold to speak. There is no background listening or wake word.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    LabeledContent("Notifications", value: "Not requested; no notification feature in this build")
                }
                Section("Local memory") {
                    HStack {
                        Text("Enable local memory")
                        Spacer()
                        Toggle("Enable local memory", isOn: Binding(
                            get: { model.memoryEnabled },
                            set: { model.setMemoryEnabled($0) }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .accessibilityLabel("Enable local memory")
                        .accessibilityIdentifier("local-memory-toggle")
                    }
                    Text("Saved memory entries: \(memoryStore.entries.count)")
                        .accessibilityIdentifier("memory-entry-count")
                    Text("Off by default. When enabled, only notes you explicitly add or replies you explicitly save enter the protected, device-local memory ledger. Chyren does not automatically remember your chats. Turning memory off attempts to delete every saved memory entry on this iPhone; Chyren warns if it cannot verify removal. Entries do not expire automatically; they remain until you delete them, turn memory off, or clear local app data. This does not erase chat history or the gateway's separate server ledger.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section("AI-generated content") {
                    Text("Chyren responses are generated by an AI model. They can be inaccurate, incomplete, biased, or unsuitable. Verify important information independently.")
                        .font(.footnote)
                    Text("Voice recordings and chat prompts are sent to the paired gateway for speech transcription and AI response generation. The gateway operator controls its server-side retention and upstream model processors.")
                        .font(.footnote)
                }
                Section("Safety, reports and local blocks") {
                    Text("The current app can save a report draft on this iPhone and locally block a conversation. Reports are not submitted to the gateway, and local blocks do not block another user or change gateway behavior.")
                        .font(.footnote)
                        .foregroundStyle(ChyrenTheme.warning)
                    Text("The paired gateway has no verified moderation-filter, report-submission, or service-level block response in this build. AI output filtering is not assured by this client; do not use it as an emergency or safety service.")
                        .font(.footnote)
                        .foregroundStyle(ChyrenTheme.warning)
                    Text("Pending local report drafts: \(safetyStore.pendingReportCount)")
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Pending local report drafts: \(safetyStore.pendingReportCount)")
                        .accessibilityIdentifier("pending-report-count")
                    Text("Locally blocked conversations: \(safetyStore.blockedConversationIDs.count)")
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Locally blocked conversations: \(safetyStore.blockedConversationIDs.count)")
                        .accessibilityIdentifier("local-block-count")
                    LabeledContent("Pending local report drafts", value: String(safetyStore.pendingReportCount))
                    if safetyStore.pendingReports.isEmpty {
                        Text("No local report drafts.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(safetyStore.pendingReports) { report in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(report.category).font(.subheadline.weight(.semibold))
                                Text(report.messageSnapshot).font(.caption).lineLimit(3).privacySensitive()
                                Text("Saved locally · not submitted")
                                    .font(.caption2)
                                    .foregroundStyle(ChyrenTheme.warning)
                                Button("Delete local report draft", role: .destructive) {
                                    model.deleteLocalReportDraft(id: report.id)
                                }
                                .font(.caption)
                            }
                        }
                    }
                    if !safetyStore.blockedConversationIDs.isEmpty {
                        ForEach(safetyStore.blockedConversationIDs.sorted(), id: \.self) { conversationID in
                            HStack {
                                Text("Conversation \(conversationID.prefix(8))")
                                Spacer()
                                Button("Unblock") { model.unblockConversationLocally(conversationID) }
                                    .font(.caption)
                            }
                        }
                    }
                }
                Section("Data boundaries") {
                    Label("Saved memory is kept in iOS-protected app files and is not sent by this client.", systemImage: "iphone")
                    Label("Local deletion does not delete or revoke the gateway's server-side records or paired token.", systemImage: "exclamationmark.shield")
                    Text("Production privacy-policy URL: NOT CONFIGURED. The publisher must provide an approved public policy URL before App Store submission.")
                        .font(.footnote)
                        .foregroundStyle(ChyrenTheme.warning)
                }
            }
            .navigationTitle("Privacy & Permissions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear { model.refreshMicrophonePermissionStatus() }
        }
    }
}

struct OutboxSheet: View {
    @ObservedObject var model: ChyrenModel

    var body: some View {
        NavigationStack {
            List {
                Section("Pending messages · \(model.pendingOutboxCount)") {
                    if model.outboxStore.pending.isEmpty {
                        ContentUnavailableView("Outbox empty", systemImage: "tray")
                    } else {
                        ForEach(model.outboxStore.pending) { item in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(item.text)
                                    .font(.subheadline)
                                    .foregroundStyle(.primary)
                                    .lineLimit(5)
                                    .privacySensitive()
                                Text("Saved \(item.createdAt.formatted(date: .abbreviated, time: .shortened)) · \(URL(string: item.gatewayBaseURL ?? "")?.host ?? "unknown gateway") · conversation \(item.conversationID.prefix(8))")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 4)
                        }
                        .onDelete { offsets in
                            for index in offsets.sorted(by: >) {
                                model.removeOutboxMessage(id: model.outboxStore.pending[index].id)
                            }
                        }
                    }
                }
                Section {
                    Button {
                        Task { await model.retryOutbox() }
                    } label: {
                        if model.isDrainingOutbox {
                            ProgressView("Sending queued messages…")
                        } else {
                            Label("Retry now", systemImage: "arrow.clockwise")
                        }
                    }
                    .disabled(!model.canRetryOutbox || model.pendingOutboxCount == 0 || model.isDrainingOutbox)
                    Text(model.gatewayConnected
                         ? (model.outboxTargetsCurrentGateway || model.pendingOutboxCount == 0
                            ? "The paired gateway is reachable."
                            : "Some queued messages target a different gateway. Switch back or delete them.")
                         : "Messages stay on this device until the paired gateway is reachable.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Offline outbox")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { EditButton() } }
        }
    }
}

struct CrewSheet: View {
    var body: some View {
        NavigationStack {
            List {
                Section("Collaborators") {
                    ContentUnavailableView(
                        "No connected crew members",
                        systemImage: "person.3",
                        description: Text("The current mobile gateway does not expose a verified invite or member-management API.")
                    )
                    ExternalLinkRow(title: "Manage collaboration in The Block", subtitle: "Share specific project pages and coordinate access in Notion", systemImage: "square.stack.3d.up", url: "https://app.notion.com/p/6bf9212a36274234a2c6044029df8439")
                }
                Section("Project workspace") {
                    ExternalLinkRow(title: "The Hood · GitHub", subtitle: "Source, implementation and verification receipts", systemImage: "chevron.left.forwardslash.chevron.right", url: "https://github.com/Mega-Therion/The-Hood")
                    ExternalLinkRow(title: "Chyren iOS repository", subtitle: "Avatar-first SwiftUI app", systemImage: "iphone", url: "https://github.com/Mega-Therion/chyren-ios")
                }
            }
            .navigationTitle("Crew & Block")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct PortalSheet: View {
    @ObservedObject var model: ChyrenModel
    let onOpenChat: () -> Void
    let onOpenMemory: () -> Void
    let onOpenCrew: () -> Void
    private let portalURL = URL(string: "https://chyren-selin.vercel.app")

    var body: some View {
        NavigationStack {
            List {
                Section("Chyren Portal") {
                    LabeledContent("Gateway", value: model.gatewayConnected ? "Connected · \(model.gatewayLabel)" : model.gatewayLabel)
                    Button(action: onOpenChat) { Label("Open chat", systemImage: "text.bubble") }
                    Button(action: onOpenMemory) { Label("Memory & Ledger", systemImage: "bookmark") }
                    Button(action: onOpenCrew) { Label("Crew & Block", systemImage: "person.3") }
                    if let portalURL {
                        Link(destination: portalURL) {
                            Label("Open full Chyren Portal", systemImage: "safari")
                        }
                    }
                }
                Section {
                    Text("The iOS app is a companion interface. Portal administration remains in the existing Chyren web application; no second backend is created here.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Portal")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct SettingsSheet: View {
    @ObservedObject var model: ChyrenModel
    @State private var gatewayURL = GatewayClient.defaultURL
    @State private var pairingCode = ""
    @State private var showForget = false
    @State private var showDeleteMemory = false
    @State private var showDeleteHistory = false
    @State private var showDeleteAllLocalData = false
    @State private var exportURL: URL?
    @State private var textExportURL: URL?
    @State private var securityError: String?
    @AppStorage("chyren.biometric-lock.enabled") private var biometricLockEnabled = false

    var body: some View {
        NavigationStack {
            Form {
                gatewaySection
                pairingSection
                localDataSection
                securitySection
                voiceSection
                accessibilitySection
                supportSection
                statusSection
                aboutSection
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                gatewayURL = model.gateway.baseURLString
                model.refreshMicrophonePermissionStatus()
            }
            .onChange(of: pairingCode) { _, value in
                if value.count > 20 { pairingCode = String(value.prefix(20)) }
            }
            .alert("Forget this paired device?", isPresented: $showForget) {
                Button("Forget device", role: .destructive) { model.forgetDevice() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This removes the paired-device token from this iPhone and permanently clears unsent messages. It does not revoke the token at the gateway, delete remote chat records, or delete any server-side account. A gateway revocation/deletion API is not yet available.")
            }
            .confirmationDialog("Delete all saved memory?", isPresented: $showDeleteMemory, titleVisibility: .visible) {
                Button("Delete saved memory", role: .destructive) { model.deleteSavedMemory() }
                Button("Cancel", role: .cancel) {}
            }
            .confirmationDialog("Clear local chat history?", isPresented: $showDeleteHistory, titleVisibility: .visible) {
                Button("Clear chat history", role: .destructive) { model.deleteChatHistory() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This also permanently clears all unsent typed messages in the local outbox. It does not delete the gateway’s separate server-side conversation ledger.")
            }
            .confirmationDialog("Delete all Chyren data on this iPhone?", isPresented: $showDeleteAllLocalData, titleVisibility: .visible) {
                Button("Delete all local data", role: .destructive) { model.deleteAllLocalData() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This clears local chats, saved memory, queued messages, local report drafts, conversation mutes, cached responses, temporary recordings, MP4 clips, exports, the paired-device token and saved gateway URL. It does NOT delete the gateway's remote ledger or revoke the server token. Those require gateway support.")
            }
        }
    }

    private var gatewaySection: some View {
        Section("Gateway") {
            TextField("HTTPS gateway URL", text: $gatewayURL)
                .textInputAutocapitalization(.never)
                .keyboardType(.URL)
                .autocorrectionDisabled()
            Button("Save gateway URL") {
                model.updateGatewayURL(gatewayURL)
            }
            HStack {
                Circle()
                    .fill(model.gatewayConnected ? ChyrenTheme.success : ChyrenTheme.danger)
                    .frame(width: 8, height: 8)
                Text(model.gatewayConnected ? "Connected · \(model.gatewayLabel)" : model.gatewayLabel)
                    .font(.footnote)
            }
            Button("Test connection") {
                model.updateGatewayURL(gatewayURL)
                Task { await model.refreshConnection() }
            }
        }
    }

    private var pairingSection: some View {
        Section {
            SecureField("One-time pairing code", text: $pairingCode)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button {
                model.updateGatewayURL(gatewayURL)
                Task {
                    await model.pair(code: pairingCode)
                    pairingCode = ""
                }
            } label: {
                if model.isPairing {
                    ProgressView()
                } else {
                    Label("Pair with Chyren", systemImage: "link")
                }
            }
            .disabled(pairingCode.trimmingCharacters(in: .whitespacesAndNewlines).count < 6 || model.isPairing)
            if model.gateway.isPaired {
                Button("Forget this device", role: .destructive) { showForget = true }
            }
        } header: {
            Text("Pair this device")
        } footer: {
            Text("Create a one-time code on the Chyren gateway. The paired-device token is stored in the iOS Keychain; provider keys never enter this app.")
        }
    }

    private var localDataSection: some View {
        Section {
            Toggle("Enable local memory", isOn: memoryBinding)
            Text("Memory is off by default. Turning it off attempts to delete all saved memory entries; Chyren warns if protected-file removal fails. Saved entries have no automatic expiry while memory remains enabled.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Button {
                exportURL = model.exportDataURL()
                textExportURL = model.exportTextURL()
            } label: {
                Label("Prepare JSON and text exports", systemImage: "square.and.arrow.up")
            }
            if let exportURL {
                ShareLink(item: exportURL) {
                    Label("Share JSON export", systemImage: "doc.text")
                }
            }
            if let textExportURL {
                ShareLink(item: textExportURL) {
                    Label("Share text export", systemImage: "doc.plaintext")
                }
            }
            Button("Delete saved memory", role: .destructive) { showDeleteMemory = true }
            Button("Clear chat history and outbox", role: .destructive) { showDeleteHistory = true }
            Button("Delete ALL local Chyren data", role: .destructive) { showDeleteAllLocalData = true }
        } header: {
            Text("Local data")
        } footer: {
            Text("Memory and chat history are stored in iOS Data Protection files. Export files are protected in the temporary directory. Neither local deletion action erases the gateway's server-side ledger or revokes the paired token remotely.")
        }
    }

    private var memoryBinding: Binding<Bool> {
        Binding(
            get: { model.memoryEnabled },
            set: { model.setMemoryEnabled($0) }
        )
    }

    private var securitySection: some View {
        Section("Security") {
            Toggle("Require Face ID, Touch ID or passcode", isOn: biometricLockBinding)
            Text("When enabled, Chyren locks when the app leaves the foreground and requires device authentication to reopen.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            if let securityError {
                Text(securityError)
                    .font(.footnote)
                    .foregroundStyle(ChyrenTheme.danger)
            }
        }
    }

    private var biometricLockBinding: Binding<Bool> {
        Binding(
            get: { biometricLockEnabled },
            set: { setBiometricLock($0) }
        )
    }

    private func setBiometricLock(_ enabled: Bool) {
        guard enabled else {
            securityError = nil
            biometricLockEnabled = false
            return
        }

        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            securityError = error?.localizedDescription ?? "Set a device passcode before enabling the app lock."
            return
        }
        securityError = nil
        biometricLockEnabled = true
    }

    private var voiceSection: some View {
        Section("Voice") {
            LabeledContent("Requested speech voice", value: "af_heart · gateway attestation required")
            LabeledContent("Speech input", value: "Whisper via paired gateway")
            LabeledContent("Interaction", value: "Press and hold")
            LabeledContent("Microphone", value: model.microphonePermissionLabel)
        }
    }

    private var accessibilitySection: some View {
        Section("Accessibility") {
            LabeledContent("Text size", value: "Follows iOS Dynamic Type")
            LabeledContent("VoiceOver", value: "System accessibility labels")
            LabeledContent("Reduce Motion", value: "Uses canonical still portrait")
            LabeledContent("Captions", value: "Always on")
        }
    }

    private var supportSection: some View {
        Section("Support & privacy") {
            Text("Public support contact: NOT CONFIGURED. The publisher must supply a monitored support email address or public contact page before submission.")
                .font(.footnote)
                .foregroundStyle(ChyrenTheme.warning)
            Text("Production privacy policy: NOT CONFIGURED. The publisher must supply the final public policy URL and make it accessible from the app and App Store Connect.")
                .font(.footnote)
                .foregroundStyle(ChyrenTheme.warning)
        }
    }

    @ViewBuilder
    private var statusSection: some View {
        if let error = model.errorMessage {
            Section("Status") {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(ChyrenTheme.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var aboutSection: some View {
        Section("About") {
            LabeledContent("Visual identity", value: "Canonical · locked")
            LabeledContent("Privacy model", value: "Paired gateway · local opt-in memory")
            LabeledContent("Release status", value: "Development build")
        }
    }
}

private struct ExternalLinkRow: View {
    let title: String
    let subtitle: String
    let systemImage: String
    let url: String

    var body: some View {
        if let destination = URL(string: url) {
            Link(destination: destination) {
                Label {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title).foregroundStyle(.primary)
                        Text(subtitle).font(.caption).foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: systemImage).foregroundStyle(ChyrenTheme.gold)
                }
            }
        }
    }
}
