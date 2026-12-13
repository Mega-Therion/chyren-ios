import SwiftUI

enum AvatarState: String, CaseIterable, Identifiable, Equatable {
    case listening, thinking, speaking, paused, offline
    var id: String { rawValue }
}

enum ChyrenTheme {
    static let void = Color(hex: 0x060605)
    static let surface = Color(hex: 0x1A1917)
    static let raised = Color(hex: 0x22201E)
    static let gold = Color(hex: 0xF5B700)
    static let cyan = Color(hex: 0x22D3EE)
    static let ink = Color(hex: 0xF9F8F6)
    static let muted = Color(hex: 0xB0AEAA)
    static let danger = Color(hex: 0xFF676F)
    static let line = Color(hex: 0x2C2A26)
    static let success = Color(hex: 0x61DF84)
    static let warning = Color(hex: 0xFFC047)

    static func stateColor(_ state: AvatarState) -> Color {
        switch state {
        case .listening: return cyan
        case .thinking, .speaking: return gold
        case .paused: return muted
        case .offline: return danger
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

struct Eyebrow: View {
    let text: String
    var color: Color = ChyrenTheme.muted

    var body: some View {
        Text(text.uppercased())
            .font(.custom("Geist", size: 10, relativeTo: .caption2).weight(.semibold))
            .tracking(2.1)
            .foregroundStyle(color)
    }
}

struct SurfacePanel<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(16)
            .background(ChyrenTheme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(ChyrenTheme.line, lineWidth: 1)
            }
    }
}
