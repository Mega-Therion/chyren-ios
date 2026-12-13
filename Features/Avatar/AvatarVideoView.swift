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

    func makeUIView(context: Context) -> PlayerSurface {
        let view = PlayerSurface()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ view: PlayerSurface, context: Context) {
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspectFill
    }
}

struct AvatarVideoView: View {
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
                if reduceMotion {
                    canonicalPortrait
                } else if let player = loop.player {
                    PlayerLayerView(player: player)
                } else {
                    canonicalPortrait
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
            .onAppear {
                if !reduceMotion { loop.play() }
            }
            .onChange(of: reduceMotion) { _, reduced in
                if reduced { loop.pause() } else { loop.play() }
            }
            .onDisappear { loop.pause() }
        }
        .accessibilityHidden(true)
    }
}
