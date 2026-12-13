import SwiftUI

enum AvatarState: String, CaseIterable, Identifiable, Equatable {
    case listening, thinking, speaking, paused, offline
    var id: String { rawValue }
}

enum ChyrenTheme {
    static let void = Color(hex: 0x060605)
    static let surface = Color(hex: 0x11110F)
    static let raised = Color(hex: 0x1B1B18)
    static let gold = Color(hex: 0xF5B700)
    static let cyan = Color(hex: 0x22D3EE)
    static let ink = Color(hex: 0xF4F2EA)
    static let muted = Color(hex: 0x92918A)
    static let danger = Color(hex: 0xFF6B62)

    static func stateColor(_ state: AvatarState) -> Color {
        switch state {
        case .listening: return cyan
        case .thinking: return gold
        case .speaking: return gold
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
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .tracking(2.1)
            .foregroundStyle(color)
    }
}

struct GlassPanel<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(16)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(.white.opacity(0.10), lineWidth: 1)
            }
    }
}
