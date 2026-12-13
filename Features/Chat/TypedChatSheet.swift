import SwiftUI

struct TypedChatSheet: View {
    @ObservedObject var model: ChyrenModel
    @Environment(\.dismiss) private var dismiss
    @State private var message = ""
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Eyebrow(text: "TEXT FALLBACK", color: ChyrenTheme.cyan)
                Text("Speak with Chyren in text when voice is unavailable or you prefer typing.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                TextField("Write a message…", text: $message, axis: .vertical)
                    .lineLimit(4...8)
                    .padding(14)
                    .background(ChyrenTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                    .focused($focused)
                Button {
                    let outgoing = message
                    message = ""
                    model.sendText(outgoing)
                    dismiss()
                } label: {
                    Label("Send to Chyren", systemImage: "arrow.up.circle.fill")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                }
                .buttonStyle(.borderedProminent)
                .tint(ChyrenTheme.gold)
                .foregroundStyle(ChyrenTheme.void)
                .disabled(message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || model.isBusy)
                if let error = model.errorMessage {
                    Text(error).font(.footnote).foregroundStyle(ChyrenTheme.danger)
                }
                Spacer()
            }
            .padding(20)
            .navigationTitle("Text Chyren")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
