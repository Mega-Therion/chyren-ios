import SwiftUI
import SafariServices

struct MemorySheet: View {
    @ObservedObject var store: ConversationStore
    let activeID: String?
    let onSelect: (String) -> Void
    let onNewConversation: () -> Void
    let onDeleteAll: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var exportURL: URL?
    @State private var showDeleteAll = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("This device keeps a private transcript cache. The Chyren gateway also maintains its own authenticated conversation ledger.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button {
                        do { exportURL = try store.exportURL() }
                        catch { exportURL = nil }
                    } label: {
                        Label("Prepare memory export", systemImage: "square.and.arrow.up")
                    }
                    if let exportURL {
                        ShareLink(item: exportURL) {
                            Label("Share JSON export", systemImage: "doc.text")
                        }
                    }
                    if let portalURL = URL(string: "https://chyrho.vercel.app") {
                        Link("Open gateway ledger in Chyren Portal", destination: portalURL)
                    }
                } header: { Text("Local memory") }

                Section("Conversations · \(store.conversations.count)") {
                    if store.conversations.isEmpty {
                        ContentUnavailableView("No saved conversations", systemImage: "text.bubble")
                    } else {
                        ForEach(store.conversations) { conversation in
                            Button {
                                onSelect(conversation.id)
                                dismiss()
                            } label: {
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(conversation.title)
                                            .font(.subheadline.weight(.semibold))
                                            .lineLimit(2)
                                        Text("\(conversation.messages.count) messages · \(conversation.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        if let last = conversation.messages.last {
                                            Text(last.text)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(2)
                                        }
                                    }
                                    Spacer(minLength: 8)
                                    if activeID == conversation.id {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(ChyrenTheme.gold)
                                    }
                                }
                                .padding(.vertical, 4)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        .onDelete { offsets in
                            for index in offsets.sorted(by: >) {
                                let id = store.conversations[index].id
                                store.delete(id)
                            }
                            if let next = store.activeConversationID { onSelect(next) }
                            else { onDeleteAll() }
                        }
                    }
                }

                Section {
                    Button("Delete all local memory", role: .destructive) {
                        showDeleteAll = true
                    }
                } footer: {
                    Text("Deleting here removes only this device's local cache. It does not claim to erase the gateway's separate server-side ledger.")
                }
            }
            .navigationTitle("Memory & Ledger")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        onNewConversation()
                        dismiss()
                    } label: { Label("New", systemImage: "plus") }
                }
                ToolbarItem(placement: .topBarTrailing) { EditButton() }
            }
            .confirmationDialog("Delete all local conversations?", isPresented: $showDeleteAll, titleVisibility: .visible) {
                Button("Delete local memory", role: .destructive) { onDeleteAll() }
                Button("Cancel", role: .cancel) {}
            }
        }
    }
}

struct CrewSheet: View {
    var body: some View {
        NavigationStack {
            List {
                Section("Workspace") {
                    ExternalLinkRow(title: "The Block · Notion", subtitle: "Dispatches, decisions and crew coordination", systemImage: "square.stack.3d.up", url: "https://app.notion.com/p/6bf9212a36274234a2c6044029df8439")
                    ExternalLinkRow(title: "The Hood · GitHub", subtitle: "Source, implementation and verification receipts", systemImage: "chevron.left.forwardslash.chevron.right", url: "https://github.com/Mega-Therion/The-Hood")
                    ExternalLinkRow(title: "Chyren iOS repository", subtitle: "Avatar-first SwiftUI app", systemImage: "iphone", url: "https://github.com/Mega-Therion/chyren-ios")
                }
                Section("Current build") {
                    Label("BLK-3131 · Avatar-first iOS", systemImage: "checkmark.circle")
                    Text("Canonical portrait/video assets are locked. The app uses the existing paired Chyren gateway and its Kokoro af_heart voice service.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Crew & Block")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct PortalSheet: View {
    private let portalURL = URL(string: "https://chyrho.vercel.app")

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Image(systemName: "square.grid.2x2")
                    .font(.system(size: 36))
                    .foregroundStyle(ChyrenTheme.gold)
                Text("Chyren Portal")
                    .font(.title2.weight(.semibold))
                Text("Open the existing Chyren portal in a secure browser view. The app does not duplicate portal administration or invent a second backend.")
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                if let portalURL {
                    SafariView(url: portalURL)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .frame(maxHeight: 420)
                }
                Spacer(minLength: 0)
            }
            .padding()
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
    @State private var exportURL: URL?

    var body: some View {
        NavigationStack {
            Form {
                Section("Gateway") {
                    TextField("HTTPS gateway URL", text: $gatewayURL)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                    Button("Save gateway URL") { model.updateGatewayURL(gatewayURL) }
                    HStack {
                        Circle()
                            .fill(model.gatewayConnected ? ChyrenTheme.cyan : ChyrenTheme.danger)
                            .frame(width: 8, height: 8)
                        Text(model.gatewayConnected ? "Connected · \(model.gatewayLabel)" : model.gatewayLabel)
                            .font(.footnote)
                    }
                    Button("Test connection") {
                        model.updateGatewayURL(gatewayURL)
                        Task { await model.refreshConnection() }
                    }
                }

                Section("Pair this device") {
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
                } footer: {
                    Text("Create a one-time code on the Chyren gateway. The paired device token is stored in the iOS Keychain; provider keys never enter this app.")
                }

                Section("Privacy & memory") {
                    Button {
                        do { exportURL = try model.conversations.exportURL() }
                        catch { model.errorMessage = error.localizedDescription }
                    } label: {
                        Label("Prepare local memory export", systemImage: "square.and.arrow.up")
                    }
                    if let exportURL {
                        ShareLink(item: exportURL) { Label("Share memory export", systemImage: "doc.text") }
                    }
                    Button("Delete all local memory", role: .destructive) { showDeleteMemory = true }
                } footer: {
                    Text("Local deletion does not erase the gateway's separate conversation ledger. Use the gateway's own retention controls for server-side records.")
                }

                Section("Voice") {
                    LabeledContent("Speech output", value: "Kokoro · af_heart")
                    LabeledContent("Speech input", value: "Local Whisper via gateway")
                    LabeledContent("Interaction", value: "Press and hold")
                    LabeledContent("Audio session", value: "iOS voiceChat")
                }

                if let error = model.errorMessage {
                    Section("Connection status") {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(ChyrenTheme.danger)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Section("About") {
                    LabeledContent("Visual identity", value: "Canonical · locked")
                    LabeledContent("Privacy model", value: "Paired gateway · local cache")
                    LabeledContent("Release status", value: "Development build")
                }
            }
            .navigationTitle("Settings & Privacy")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { gatewayURL = model.gateway.baseURLString }
            .onChange(of: pairingCode) { _, value in
                if value.count > 20 { pairingCode = String(value.prefix(20)) }
            }
            .alert("Forget this paired device?", isPresented: $showForget) {
                Button("Forget device", role: .destructive) { model.forgetDevice() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This removes the device token from this iPhone. You can pair it again later.")
            }
            .confirmationDialog("Delete all local memory?", isPresented: $showDeleteMemory, titleVisibility: .visible) {
                Button("Delete local memory", role: .destructive) { model.deleteLocalMemory() }
                Button("Cancel", role: .cancel) {}
            }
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

private struct SafariView: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }
    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}
