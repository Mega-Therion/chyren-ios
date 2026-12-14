import SwiftUI
import LocalAuthentication

@main
@MainActor
struct ChyrenApp: App {
    @StateObject private var model: ChyrenModel
    @AppStorage("chyren.ai-disclosure-seen.v1") private var hasSeenDisclosure = false
    @AppStorage("chyren.biometric-lock.enabled") private var biometricLockEnabled = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var isUnlocked = false
    @State private var lockError: String?
    @State private var privacyShieldVisible = false

    init() {
#if CHYREN_UI_TESTING
        let arguments = Set(ProcessInfo.processInfo.arguments)
        if arguments.contains("--ui-testing") || arguments.contains("--ui-testing-unconfigured") {
            UserDefaults.standard.set(true, forKey: "chyren.ai-disclosure-seen.v1")
            UserDefaults.standard.set(false, forKey: "chyren.memory.enabled")
            let conversations = ConversationStore()
            _ = conversations.deleteAll()
            let outbox = OutboxStore()
            _ = outbox.clear()
            let memory = MemoryStore()
            _ = memory.deleteAll()
            let safety = LocalSafetyStore()
            _ = safety.clear()
            let gateway: GatewayServicing
            if arguments.contains("--ui-testing-unconfigured") {
                let client = GatewayClient()
                client.baseURLString = ""
                gateway = client
            } else {
                gateway = UITestGatewayService()
            }
            _model = StateObject(wrappedValue: ChyrenModel(
                gateway: gateway,
                conversations: conversations,
                outboxStore: outbox,
                memoryStore: memory,
                safetyStore: safety
            ))
        } else {
            _model = StateObject(wrappedValue: ChyrenModel())
        }
#else
        _model = StateObject(wrappedValue: ChyrenModel())
#endif
    }

    init(model: ChyrenModel) {
        _model = StateObject(wrappedValue: model)
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if biometricLockEnabled && !isUnlocked {
                    AppLockView(error: lockError, onUnlock: authenticate)
                } else if hasSeenDisclosure {
                    AvatarView()
                } else {
                    MeetChyrenView(model: model) {
                        hasSeenDisclosure = true
                        model.activeSheet = .privacy
                    }
                }
            }
            .environmentObject(model)
            .preferredColorScheme(.dark)
            .overlay {
                if privacyShieldVisible {
                    ZStack {
                        ChyrenTheme.void.ignoresSafeArea()
                        VStack(spacing: 12) {
                            Image("ChyrenMark").resizable().scaledToFit().frame(width: 64, height: 64)
                            Text("Chyren is protected")
                                .font(.custom("Archivo", size: 20, relativeTo: .title2))
                                .foregroundStyle(ChyrenTheme.ink)
                            Text("Conversation content is hidden while the app is inactive.")
                                .font(.footnote)
                                .foregroundStyle(ChyrenTheme.muted)
                        }
                        .padding(28)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Chyren is protected. Conversation content is hidden while the app is inactive.")
                    .zIndex(1000)
                }
            }
            .task {
                model.setAppActive(true)
                await model.refreshConnection()
                model.startOutboxReconnectMonitor()
            }
            .onAppear {
                if biometricLockEnabled { authenticate() } else { isUnlocked = true }
            }
            .onChange(of: biometricLockEnabled) { _, enabled in
                if enabled {
                    isUnlocked = false
                    authenticate()
                } else {
                    isUnlocked = true
                    lockError = nil
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background || phase == .inactive {
                    privacyShieldVisible = true
                    model.interrupt()
                    model.setAppActive(false)
                    if phase == .background && biometricLockEnabled { isUnlocked = false }
                } else if phase == .active {
                    privacyShieldVisible = false
                    model.setAppActive(true)
                    if biometricLockEnabled && !isUnlocked { authenticate() }
                    if model.pendingOutboxCount > 0 {
                        Task {
                            await model.refreshConnection()
                            model.startOutboxReconnectMonitor()
                        }
                    }
                }
            }
        }
    }

    private func authenticate() {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            lockError = error?.localizedDescription ?? "Device authentication is not available."
            return
        }
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Unlock Chyren") { success, authError in
            DispatchQueue.main.async {
                isUnlocked = success
                lockError = success ? nil : (authError?.localizedDescription ?? "Authentication was not completed.")
            }
        }
    }
}

private struct AppLockView: View {
    let error: String?
    let onUnlock: () -> Void

    var body: some View {
        ZStack {
            ChyrenTheme.void.ignoresSafeArea()
            VStack(spacing: 18) {
                Image("ChyrenMark")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 88, height: 88)
                Text("Chyren is locked")
                    .font(.custom("Archivo", size: 26, relativeTo: .title))
                    .foregroundStyle(ChyrenTheme.ink)
                Text("Unlock with Face ID, Touch ID, or your device passcode.")
                    .font(.custom("Geist", size: 14, relativeTo: .body))
                    .foregroundStyle(ChyrenTheme.muted)
                    .multilineTextAlignment(.center)
                if let error {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(ChyrenTheme.danger)
                        .multilineTextAlignment(.center)
                }
                Button("Unlock Chyren", action: onUnlock)
                    .font(.custom("Geist", size: 15, relativeTo: .body).weight(.semibold))
                    .foregroundStyle(ChyrenTheme.void)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(ChyrenTheme.gold, in: Capsule())
            }
            .padding(28)
            .frame(maxWidth: 420)
        }
    }
}

private struct MeetChyrenView: View {
    @ObservedObject var model: ChyrenModel
    let onContinue: () -> Void
    @State private var showPrivacy = false

    var body: some View {
        ZStack {
            ChyrenTheme.void.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 20) {
                    Image("ChyrenMark")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 104, height: 104)
                        .accessibilityHidden(true)
                        .padding(.top, 42)
                    Eyebrow(text: "VOICE-FIRST COMPANION", color: ChyrenTheme.gold)
                    Text("Meet Chyren")
                        .font(.custom("Archivo", size: 32, relativeTo: .largeTitle))
                        .foregroundStyle(ChyrenTheme.ink)
                    Text("A direct interface to the Chyren gateway you choose and pair with. Gateway operators control their own retention and processing.")
                        .font(.custom("Geist", size: 18, relativeTo: .title3))
                        .foregroundStyle(ChyrenTheme.ink)
                        .multilineTextAlignment(.center)
                    VStack(alignment: .leading, spacing: 12) {
                        Label("No separate Chyren account. Pair with a gateway you control.", systemImage: "link")
                        Label("No subscription or in-app purchase in this client. Your gateway or model provider may have its own costs.", systemImage: "checkmark.circle")
                        Label("Local memory is off by default. Only notes you explicitly save enter its ledger.", systemImage: "bookmark")
                    }
                    .font(.custom("Geist", size: 14, relativeTo: .body))
                    .foregroundStyle(ChyrenTheme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(18)
                    .background(ChyrenTheme.surface, in: RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(ChyrenTheme.line, lineWidth: 1))

                    Text("Chyren generates responses using AI models. Responses can be wrong; verify important information. Gateway safety filtering is not verified by this client. Voice recordings and chat messages are sent to the gateway you pair with for processing. The gateway maintains its own conversation ledger; this device keeps a separate local chat history.")
                        .font(.custom("Geist", size: 14, relativeTo: .body))
                        .foregroundStyle(ChyrenTheme.muted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)

                    Button(action: onContinue) {
                        Text("Begin")
                            .font(.custom("Geist", size: 15, relativeTo: .body).weight(.semibold))
                            .foregroundStyle(ChyrenTheme.void)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(ChyrenTheme.gold, in: Capsule())
                    }
                    Button("How privacy works") { showPrivacy = true }
                        .font(.custom("Geist", size: 13, relativeTo: .footnote))
                        .foregroundStyle(ChyrenTheme.cyan)
                    Text("Production privacy-policy link is not configured yet. The publisher must provide the final public privacy-policy URL before release.")
                        .font(.custom("Geist", size: 12, relativeTo: .footnote))
                        .foregroundStyle(ChyrenTheme.warning)
                        .multilineTextAlignment(.center)
                    Spacer(minLength: 24)
                }
                .padding(.horizontal, 28)
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity)
            }
        }
        .sheet(isPresented: $showPrivacy) {
            PrivacyPermissionsSheet(model: model)
        }
    }
}
