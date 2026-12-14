import SwiftUI
import AVKit
import UIKit

@MainActor
private final class AvatarVideoLoop: ObservableObject {
    @Published private(set) var player: AVQueuePlayer?
    private var looper: AVPlayerLooper?

    init() {
        guard let url = Bundle.main.url(
            forResource: "f4cc7ee72d6556fb962579dca49325e349c0e17241f50a139ba96ffb720dbaf2",
            withExtension: "mp4",
            subdirectory: "canonical"
        ) else { return }
        let item = AVPlayerItem(url: url)
        let queue = AVQueuePlayer()
        queue.isMuted = true
        queue.actionAtItemEnd = .advance
        looper = AVPlayerLooper(player: queue, templateItem: item)
        player = queue
    }

    func play() { player?.play() }
    func pause() { player?.pause() }
}

private final class PlayerSurface: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

private struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer
    let onFirstFrame: () -> Void

    final class Coordinator {
        var onFirstFrame: () -> Void
        var observation: NSKeyValueObservation?
        init(onFirstFrame: @escaping () -> Void) { self.onFirstFrame = onFirstFrame }
    }

    func makeCoordinator() -> Coordinator { Coordinator(onFirstFrame: onFirstFrame) }

    func makeUIView(context: Context) -> PlayerSurface {
        let view = PlayerSurface()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspectFill
        let coordinator = context.coordinator
        coordinator.observation = view.playerLayer.observe(\.isReadyForDisplay, options: [.new]) { [weak coordinator] layer, _ in
            guard layer.isReadyForDisplay else { return }
            DispatchQueue.main.async { coordinator?.onFirstFrame() }
        }
        return view
    }

    func updateUIView(_ view: PlayerSurface, context: Context) {
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspectFill
        context.coordinator.onFirstFrame = onFirstFrame
    }

    static func dismantleUIView(_ view: PlayerSurface, coordinator: Coordinator) {
        coordinator.observation = nil
        view.playerLayer.player = nil
    }
}

struct AvatarVideoView: View {
    @EnvironmentObject private var model: ChyrenModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var loop = AvatarVideoLoop()

    private var canonicalPortrait: some View {
        Group {
            if let url = Bundle.main.url(
                forResource: "Portrait_subject_looking_at_camera_33a59cd1_2K",
                withExtension: "jpg",
                subdirectory: "canonical"
            ), let image = UIImage(contentsOfFile: url.path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ChyrenTheme.void
            }
        }
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                if reduceMotion || model.forcePortraitFallback {
                    canonicalPortrait
                } else if let speechPlayer = model.speechVideoPlayer {
                    PlayerLayerView(player: speechPlayer, onFirstFrame: model.markAvatarFirstFrame)
                } else if let idlePlayer = loop.player {
                    PlayerLayerView(player: idlePlayer, onFirstFrame: {})
                } else {
                    canonicalPortrait
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
            .onAppear { updateIdleLoop() }
            .onChange(of: reduceMotion) { _, _ in updateIdleLoop() }
            .onChange(of: model.speechVideoPlayer != nil) { _, _ in updateIdleLoop() }
            .onChange(of: model.forcePortraitFallback) { _, _ in updateIdleLoop() }
            .onDisappear { loop.pause() }
        }
        .accessibilityHidden(true)
    }

    private func updateIdleLoop() {
        if reduceMotion || model.forcePortraitFallback || model.speechVideoPlayer != nil {
            loop.pause()
        } else {
            loop.play()
        }
    }
}
