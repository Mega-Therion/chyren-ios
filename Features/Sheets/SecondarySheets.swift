import SwiftUI
import UIKit
import LocalAuthentication

struct MemorySheet: View {
    @ObservedObject var memoryStore: MemoryStore
    @ObservedObject var conversations: ConversationStore
    @ObservedObject var outboxStore: OutboxStore
    let memoryEnabled: Bool
    let onAddMemory: () -> Void
    let onOpenEntry: (LocalMemoryEntry) -> Void
    let onOpenChat: () -> Void
    let onOpenPrivacy: () -> Void
    let onDeleteAll: () -> Void
    @State private var exportURL: URL?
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
                        do { exportURL = try conversations.exportURL(memoryEntries: memoryStore.entries, pendingOutbox: outboxStore.pending) }
                        catch { exportURL = nil }
                    } label: {
                        Label("Prepare all-data JSON export", systemImage: "square.and.arrow.up")
                    }
                    if let exportURL {
                        ShareLink(item: exportURL) {
                            Label("Share JSON export", systemImage: "doc.text")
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
                        Text("This clears only saved entries on this iPhone. It does not delete chat history or the gateway's separate server-side ledger.")
                    }
                }
            }
            .navigationTitle("Memory & Ledger")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { EditButton() } }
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
    let onSave: (String, String) -> Void
    let onDelete: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var content: String
    @State private var showDelete = false

    init(entry: LocalMemoryEntry?, memoryEnabled: Bool, onSave: @escaping (String, String) -> Void, onDelete: @escaping () -> Void) {
        self.entry = entry
        self.memoryEnabled = memoryEnabled
        self.onSave = onSave
        self.onDelete = onDelete
        _title = State(initialValue: entry?.title ?? "")
        _content = State(initialValue: entry?.content ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Memory entry") {
                    TextField("Title", text: $title)
                    TextEditor(text: $content)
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
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") {
                        onSave(title, content)
                        dismiss()
                    }
                    .disabled(!memoryEnabled || content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .confirmationDialog("Delete this saved memory?", isPresented: $showDelete, titleVisibility: .visible) {
                Button("Delete entry", role: .destructive) {
                    onDelete()
                    dismiss()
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
    }
}

struct PrivacyPermissionsSheet: View {
    @ObservedObject var model: ChyrenModel
    @Environment(\.dismiss) private var dismiss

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
                    Toggle("Enable local memory", isOn: Binding(
                        get: { model.memoryEnabled },
                        set: { model.setMemoryEnabled($0) }
                    ))
                    Text("Off by default. Only entries you explicitly add or save from a reply enter the local ledger. Turning it off prevents new saves; existing entries remain until you delete them.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section("Data boundaries") {
                    Label("Voice and chat are sent to your paired gateway for processing.", systemImage: "network")
                    Label("Saved memory notes stay on this device.", systemImage: "iphone")
                    Label("Deleting local data does not erase the gateway's separate ledger.", systemImage: "exclamationmark.shield")
                    Link("Privacy policy", destination: URL(string: "https://github.com/Mega-Therion/chyren-ios/blob/main/docs/PRIVACY.md")!)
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
    @State private var exportURL: URL?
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
                Text("This removes the paired-device token and permanently clears all unsent messages in the local outbox. Your saved local chat history remains. You can pair again later.")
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
            Button {
                exportURL = model.exportDataURL()
            } label: {
                Label("Export all data (JSON)", systemImage: "square.and.arrow.up")
            }
            if let exportURL {
                ShareLink(item: exportURL) {
                    Label("Share JSON export", systemImage: "doc.text")
                }
            }
            Button("Delete saved memory", role: .destructive) { showDeleteMemory = true }
            Button("Clear chat history", role: .destructive) { showDeleteHistory = true }
        } header: {
            Text("Local data")
        } footer: {
            Text("Saved memory is local and opt-in. Chat history is a separate local cache. Neither action erases the gateway's server-side ledger.")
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
            LabeledContent("Speech output", value: "Kokoro · af_heart")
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
            ExternalLinkRow(
                title: "Privacy policy",
                subtitle: "Data flow, retention and deletion boundaries",
                systemImage: "hand.raised",
                url: "https://github.com/Mega-Therion/chyren-ios/blob/main/docs/PRIVACY.md"
            )
            ExternalLinkRow(
                title: "Support",
                subtitle: "Report a client issue",
                systemImage: "questionmark.circle",
                url: "https://github.com/Mega-Therion/chyren-ios/issues"
            )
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
