import SwiftUI

struct ChatHomeSheet: View {
    @ObservedObject var model: ChyrenModel
    @ObservedObject var conversations: ConversationStore
    let onOpenChat: (String?) -> Void

    var body: some View {
        NavigationStack {
            List {
                Section("Start") {
                    Button {
                        model.newConversation()
                        onOpenChat(nil)
                    } label: {
                        Label("New conversation", systemImage: "plus.bubble")
                    }
                }
                Section("Prompts") {
                    promptRow("Outline a decision", prompt: "Help me outline a decision. Clarify the goal, options, constraints, and trade-offs.")
                    promptRow("Organize notes", prompt: "Help me organize the notes I paste here into clear themes, decisions, and next actions.")
                    promptRow("Summarize notes", prompt: "Help me summarize the notes I provide into clear points and next actions.")
                }
                Section("Recent conversations") {
                    if conversations.conversations.isEmpty {
                        ContentUnavailableView("No chat history yet", systemImage: "text.bubble")
                    } else {
                        ForEach(conversations.conversations.prefix(8)) { conversation in
                            Button {
                                model.selectConversation(conversation.id)
                                onOpenChat(nil)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(conversation.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text(conversation.messages.last?.text ?? "No messages yet")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                    Text(conversation.updatedAt.formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption2)
                                        .foregroundStyle(ChyrenTheme.muted)
                                }
                                .padding(.vertical, 4)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .navigationTitle("Chat with Chyren")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func promptRow(_ title: String, prompt: String) -> some View {
        Button {
            model.newConversation()
            onOpenChat(prompt)
        } label: {
            Label(title, systemImage: "sparkle")
        }
    }
}

struct TypedChatSheet: View {
    @ObservedObject var model: ChyrenModel
    @ObservedObject var conversations: ConversationStore
    @Environment(\.dismiss) private var dismiss
    @State private var message: String
    @State private var reportTarget: ConversationMessage?
    @State private var showLocalBlockConfirmation = false
    @FocusState private var focused: Bool
    let onDismiss: () -> Void

    init(model: ChyrenModel, initialPrompt: String? = nil, onDismiss: @escaping () -> Void = {}) {
        self.model = model
        self.conversations = model.conversations
        self.onDismiss = onDismiss
        _message = State(initialValue: initialPrompt ?? "")
    }

    private var activeConversation: LocalConversation? {
        conversations.activeConversationID.flatMap { id in conversations.conversations.first(where: { $0.id == id }) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                if let activeConversation, !activeConversation.messages.isEmpty {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(activeConversation.messages) { item in
                                ChatMessageBubble(
                                    message: item,
                                    onReport: { reportTarget = item },
                                    onBlockConversation: { showLocalBlockConfirmation = true }
                                )
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        Eyebrow(text: "TEXT FALLBACK", color: ChyrenTheme.cyan)
                        Text("Speak with Chyren in text when voice is unavailable or you prefer typing.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text("Your conversation stays in the local chat history. Save any reply to the separate memory ledger only when you choose.")
                            .font(.footnote)
                            .foregroundStyle(ChyrenTheme.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(18)
                    .background(ChyrenTheme.surface, in: RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(ChyrenTheme.line, lineWidth: 1))
                    .padding(.horizontal, 16)
                    Spacer(minLength: 0)
                }

                if let activeConversation, model.safetyStore.isConversationBlocked(activeConversation.id) {
                    HStack(spacing: 10) {
                        Image(systemName: "hand.raised.fill").foregroundStyle(ChyrenTheme.warning)
                        Text("This conversation is blocked locally. Chyren will not send new turns from it.")
                            .font(.footnote)
                            .foregroundStyle(ChyrenTheme.muted)
                        Spacer()
                        Button("Unblock") { model.unblockConversationLocally(activeConversation.id) }
                            .font(.caption.weight(.semibold))
                    }
                    .padding(.horizontal, 16)
                }

                Text("Chyren responses are generated by AI and may be inaccurate, incomplete, or unsuitable. Check important information independently. Gateway safety filtering is not verified by this client.")
                    .font(.caption)
                    .foregroundStyle(ChyrenTheme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)

                if model.isBusy {
                    HStack(spacing: 10) {
                        ProgressView()
                            .tint(ChyrenTheme.gold)
                        Text(model.state == .speaking ? "Chyren is speaking…" : "Chyren is thinking…")
                            .font(.footnote)
                            .foregroundStyle(ChyrenTheme.muted)
                        Spacer()
                        Button("Stop", action: model.interrupt)
                            .font(.caption.weight(.semibold))
                            .tint(ChyrenTheme.danger)
                    }
                    .padding(.horizontal, 16)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(model.state == .speaking ? "Chyren is speaking. Stop response." : "Chyren is thinking. Stop response.")
                }

                if !model.lastAssistantText.isEmpty {
                    HStack {
                        if model.memoryEnabled {
                            Button(action: model.saveLastAssistantToMemory) {
                                Label("Save last reply to memory", systemImage: "bookmark")
                                    .font(.caption.weight(.semibold))
                            }
                            .buttonStyle(.bordered)
                            .tint(ChyrenTheme.gold)
                        } else {
                            Button {
                                model.activeSheet = .privacy
                            } label: {
                                Label("Enable memory to save", systemImage: "bookmark")
                                    .font(.caption)
                            }
                            .buttonStyle(.bordered)
                            .tint(ChyrenTheme.muted)
                        }
                    }
                    .padding(.horizontal, 16)
                }

                if model.pendingOutboxCount > 0 && !model.gatewayConnected {
                    Label(
                        "\(model.pendingOutboxCount) message(s) saved on this iPhone; waiting for the paired gateway.",
                        systemImage: "tray.full"
                    )
                    .font(.footnote)
                    .foregroundStyle(ChyrenTheme.warning)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .accessibilityElement(children: .combine)
                }

                if let error = model.errorMessage {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(ChyrenTheme.danger)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                }

                HStack(alignment: .bottom, spacing: 10) {
                    TextField("Write a message…", text: $message, axis: .vertical)
                        .lineLimit(2...6)
                        .padding(12)
                        .background(ChyrenTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(ChyrenTheme.line, lineWidth: 1))
                        .focused($focused)
                    Button {
                        let outgoing = message.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !outgoing.isEmpty else { return }
                        message = ""
                        model.sendText(outgoing)
                        focused = false
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(ChyrenTheme.void)
                            .frame(width: 44, height: 44)
                            .background(ChyrenTheme.gold, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(
                        message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                        model.isBusy || model.isRecording ||
                        (activeConversation.map { model.safetyStore.isConversationBlocked($0.id) } ?? false)
                    )
                    .accessibilityLabel("Send message")
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
            .background(ChyrenTheme.void)
            .navigationTitle("Chat")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("New") { model.newConversation(); message = "" }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear { focused = true }
            .onDisappear { onDismiss() }
            .confirmationDialog("Block this conversation on this iPhone?", isPresented: $showLocalBlockConfirmation, titleVisibility: .visible) {
                Button("Block this conversation locally", role: .destructive) {
                    if let activeConversation { model.blockConversationLocally(activeConversation.id) }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This prevents new turns from this conversation on this iPhone. It does not block a remote user or change gateway behavior.")
            }
            .sheet(item: $reportTarget) { item in
                ReportMessageSheet(message: item) { category, details in
                    if let activeConversation {
                        model.enqueueSafetyReport(
                            message: item,
                            conversationID: activeConversation.id,
                            category: category,
                            details: details
                        )
                    }
                    reportTarget = nil
                }
            }
        }
    }
}

private struct ChatMessageBubble: View {
    let message: ConversationMessage
    let onReport: () -> Void
    let onBlockConversation: () -> Void

    private var isUser: Bool { message.role == "user" }

    var body: some View {
        HStack {
            if isUser { Spacer(minLength: 38) }
            Text(message.text)
                .font(.body)
                .foregroundStyle(isUser ? ChyrenTheme.void : ChyrenTheme.ink)
                .textSelection(.enabled)
                .privacySensitive()
                .padding(13)
                .background(isUser ? ChyrenTheme.gold : ChyrenTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(isUser ? ChyrenTheme.gold : ChyrenTheme.line, lineWidth: 1))
                .contextMenu {
                    if !isUser {
                        Button("Report this AI response", systemImage: "exclamationmark.bubble", action: onReport)
                        Button("Block this conversation locally", systemImage: "hand.raised", role: .destructive, action: onBlockConversation)
                    }
                }
            if !isUser { Spacer(minLength: 38) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(isUser ? "You" : "Chyren"): \(message.text)")
    }
}

private struct ReportMessageSheet: View {
    let message: ConversationMessage
    let onSubmit: (String, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var category = "Harmful or unsafe"
    @State private var details = ""

    private let categories = [
        "Harmful or unsafe",
        "Harassment or hateful",
        "Sexual content",
        "Privacy concern",
        "Misleading or inaccurate",
        "Other"
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("Report reason") {
                    Picker("Category", selection: $category) {
                        ForEach(categories, id: \.self) { Text($0) }
                    }
                    TextField("Additional details (optional)", text: $details, axis: .vertical)
                        .lineLimit(3...6)
                }
                Section("Reported response") {
                    Text(message.text)
                        .font(.footnote)
                        .textSelection(.enabled)
                        .privacySensitive()
                }
                Section("Delivery status") {
                    Text("This report will be saved in an encrypted, device-protected local queue. It will NOT be sent or acknowledged by the Chyren gateway until a reporting endpoint is implemented.")
                        .font(.footnote)
                        .foregroundStyle(ChyrenTheme.warning)
                }
            }
            .navigationTitle("Report AI response")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save report locally") {
                        onSubmit(category, details)
                        dismiss()
                    }
                }
            }
        }
    }
}
