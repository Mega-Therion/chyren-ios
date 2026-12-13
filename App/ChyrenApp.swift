import SwiftUI

@main
struct ChyrenApp: App {
    @StateObject private var model = ChyrenModel()
    @AppStorage("chyren.ai-disclosure-seen.v1") private var hasSeenDisclosure = false

    var body: some Scene {
        WindowGroup {
            Group {
                if hasSeenDisclosure {
                    AvatarView()
                } else {
                    AIDisclosureView {
                        hasSeenDisclosure = true
                    }
                }
            }
            .environmentObject(model)
            .preferredColorScheme(.dark)
        }
    }
}

private struct AIDisclosureView: View {
    let onContinue: () -> Void

    var body: some View {
        ZStack {
            ChyrenTheme.void.ignoresSafeArea()
            VStack(spacing: 22) {
                Spacer()
                Image("ChyrenMark")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 104, height: 104)
                    .accessibilityHidden(true)
                Text("CHYREN")
                    .font(.custom("Archivo", size: 30, relativeTo: .largeTitle))
                    .tracking(5)
                    .foregroundStyle(ChyrenTheme.gold)
                Text("A private AI-powered companion.")
                    .font(.custom("Geist", size: 18, relativeTo: .title3))
                    .foregroundStyle(ChyrenTheme.ink)
                Text("Chyren generates responses using AI models. Responses can be wrong; verify important information. Voice is sent to the Chyren gateway you pair with for transcription and response. This device keeps a local conversation cache that you can export or delete.")
                    .font(.custom("Geist", size: 15, relativeTo: .body))
                    .foregroundStyle(ChyrenTheme.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button(action: onContinue) {
                    Text("Continue")
                        .font(.custom("Geist", size: 15, relativeTo: .body).weight(.semibold))
                        .foregroundStyle(ChyrenTheme.void)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(ChyrenTheme.gold, in: Capsule())
                }
                if let privacyURL = URL(string: "https://github.com/Mega-Therion/chyren-ios/blob/main/docs/PRIVACY.md") {
                    Link("Read privacy details", destination: privacyURL)
                        .font(.custom("Geist", size: 13, relativeTo: .footnote))
                        .foregroundStyle(ChyrenTheme.cyan)
                }
                Spacer()
            }
            .padding(28)
            .frame(maxWidth: 480)
        }
    }
}
