import SwiftUI

struct AvatarView: View {
    @EnvironmentObject private var model: ChyrenModel

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                ChyrenTheme.void.ignoresSafeArea()
                VStack(spacing: 14) {
                    header
                        .padding(.horizontal, 22)
                        .padding(.top, 8)

                    AvatarVideoView()
                        .overlay {
                            LinearGradient(
                                stops: [
                                    .init(color: .black.opacity(0.12), location: 0),
                                    .init(color: .clear, location: 0.42),
                                    .init(color: ChyrenTheme.void.opacity(0.92), location: 1)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        }
                        .overlay(alignment: .top) {
                            Text("CHYREN")
                                .font(.system(size: 14, weight: .medium, design: .rounded))
                                .tracking(7)
                                .foregroundStyle(ChyrenTheme.gold.opacity(0.9))
                                .padding(.top, 20)
                        }
                        .overlay(alignment: .bottom) {
                            VStack(spacing: 5) {
                                Text("A PRIVATE CHANNEL")
                                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                                    .tracking(2.2)
                                    .foregroundStyle(.white.opacity(0.68))
                                Text(model.state == .speaking ? "Interrupt me whenever you need." : "Tap the portrait to interrupt.")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.white.opacity(0.86))
                            }
                            .padding(.bottom, 18)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 28, style: .continuous)
                                .stroke(.white.opacity(0.08), lineWidth: 1)
                        }
                        .frame(height: min(geometry.size.height * 0.52, 460))
                        .padding(.horizontal, 14)
                        .onTapGesture { model.interrupt() }

                    captionRail
                        .padding(.horizontal, 18)

                    PhonemeTimelineView(spans: model.spans, activeIndex: model.activeSpanIndex)
                        .padding(.horizontal, 18)

                    if let error = model.errorMessage {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(ChyrenTheme.danger)
                            Text(error)
                                .font(.system(size: 12))
                                .foregroundStyle(ChyrenTheme.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, 20)
                    }

                    Spacer(minLength: 0)
                    controls
                        .padding(.horizontal, 20)
                    navigation
                        .padding(.horizontal, 24)
                        .padding(.bottom, 10)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .simultaneousGesture(
                DragGesture(minimumDistance: 50)
                    .onEnded { value in
                        if value.translation.height < -75 {
                            model.activeSheet = .typed
                        } else if value.translation.height > 90 {
                            model.activeSheet = nil
                            model.interrupt()
                        }
                    }
            )
        }
        .sheet(item: $model.activeSheet) { sheet in
            switch sheet {
            case .memory: MemorySheet(store: model.conversations)
            case .crew: CrewSheet()
            case .portal: PortalSheet()
            case .settings: SettingsSheet(model: model)
            case .typed: TypedChatSheet(model: model)
            }
        }
        .task { await model.refreshConnection() }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Eyebrow(text: "SOVEREIGN COMPANION", color: ChyrenTheme.gold)
                Text("Chyren")
                    .font(.system(size: 24, weight: .medium, design: .rounded))
                    .foregroundStyle(ChyrenTheme.ink)
            }
            Spacer()
            HStack(spacing: 7) {
                Circle()
                    .fill(ChyrenTheme.stateColor(model.state))
                    .frame(width: 7, height: 7)
                    .shadow(color: ChyrenTheme.stateColor(model.state).opacity(0.7), radius: 7)
                Text(model.stateLabel)
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .tracking(1.3)
                    .foregroundStyle(ChyrenTheme.stateColor(model.state))
                if model.state == .listening {
                    Image(systemName: "mic.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(ChyrenTheme.cyan)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(ChyrenTheme.surface, in: Capsule())
        }
    }

    private var captionRail: some View {
        GlassPanel {
            VStack(alignment: .leading, spacing: 8) {
                Eyebrow(text: "LIVE CAPTIONS", color: ChyrenTheme.cyan)
                Text(model.captionText)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(ChyrenTheme.ink)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityLabel("Current conversation caption: \(model.captionText)")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var controls: some View {
        VStack(spacing: 8) {
            Text(model.isRecording ? "MICROPHONE LIVE · RELEASE TO SEND" : "PRESS AND HOLD TO SPEAK")
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .tracking(1.3)
                .foregroundStyle(model.isRecording ? ChyrenTheme.cyan : ChyrenTheme.muted)
            Text(model.isRecording ? "Listening…" : "Your voice is transcribed by Chyren's local Whisper service.")
                .font(.system(size: 10))
                .foregroundStyle(ChyrenTheme.muted)
                .lineLimit(1)
            Text(model.isRecording ? "RELEASE TO SEND" : "HOLD TO SPEAK")
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .tracking(1.5)
                .foregroundStyle(ChyrenTheme.void)
                .frame(width: 190, height: 46)
                .background(model.isRecording ? ChyrenTheme.cyan : ChyrenTheme.gold, in: Capsule())
                .shadow(color: (model.isRecording ? ChyrenTheme.cyan : ChyrenTheme.gold).opacity(0.22), radius: 14, y: 4)
                .gesture(
                    LongPressGesture(minimumDuration: 0.28)
                        .onChanged { pressing in
                            if pressing { model.beginPushToTalk() }
                        }
                        .onEnded { _ in model.endPushToTalk() }
                )
                .accessibilityLabel("Press and hold to speak. Release to send.")
                .accessibilityHint("The microphone is active only while the Listening state is visible.")
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 5)
    }

    private var navigation: some View {
        HStack(spacing: 0) {
            navButton("Memory", icon: "brain.head.profile", sheet: .memory)
            navButton("Crew", icon: "person.3", sheet: .crew)
            navButton("Portal", icon: "square.grid.2x2", sheet: .portal)
            navButton("Settings", icon: "slider.horizontal.3", sheet: .settings)
            navButton("Text", icon: "keyboard", sheet: .typed)
        }
    }

    private func navButton(_ title: String, icon: String, sheet: AppSheet) -> some View {
        Button {
            model.activeSheet = sheet
        } label: {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .medium))
                Text(title)
                    .font(.system(size: 9, weight: .medium))
            }
            .foregroundStyle(ChyrenTheme.muted)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}
