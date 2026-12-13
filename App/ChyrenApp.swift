import SwiftUI

@main
struct ChyrenApp: App {
    @StateObject private var model = ChyrenModel()

    var body: some Scene {
        WindowGroup {
            AvatarView()
                .environmentObject(model)
                .preferredColorScheme(.dark)
        }
    }
}
