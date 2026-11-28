#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import AVFoundation
import AVKit
import StillsData
import StillsImport

/// Owns the AVPlayer and its boundary observer so they can be torn down together.
@MainActor
final class ClipPlayerBox {
    var player: AVPlayer?
    private var token: Any?

    func configure(url: URL, start: Double, end: Double?) async {
        teardown()
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        let p = AVPlayer(url: url)
        player = p
        _ = await p.seek(
            to: CMTime(seconds: max(0, start), preferredTimescale: 600),
            toleranceBefore: .zero,
            toleranceAfter: .zero
        )
        if let end, end > start {
            let time = NSValue(time: CMTime(seconds: end, preferredTimescale: 600))
            token = p.addBoundaryTimeObserver(forTimes: [time], queue: .main) { [weak p] in
                p?.pause()
            }
        }
        p.play()
    }

    func teardown() {
        if let token, let player { player.removeTimeObserver(token) }
        token = nil
        player?.pause()
        player = nil
    }
}

/// Plays a recipe's video from `start`, pausing at `end` when given.
public struct ClipPlayerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.importController) private var importController

    private let recipe: Recipe
    private let start: Double
    private let end: Double?
    private let title: String?

    @State private var box = ClipPlayerBox()
    @State private var player: AVPlayer?
    @State private var failed = false

    public init(recipe: Recipe, start: Double, end: Double? = nil, title: String? = nil) {
        self.recipe = recipe
        self.start = start
        self.end = end
        self.title = title
    }

    public var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let player {
                VideoPlayer(player: player)
                    .ignoresSafeArea()
            } else if failed {
                VStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.title)
                        .accessibilityHidden(true)
                    Text("Couldn’t open the video.")
                        .font(.subheadline)
                    Text("It may have been removed from Photos.")
                        .font(.footnote)
                        .foregroundStyle(Color.white.opacity(0.7))
                }
                .foregroundStyle(Color.white)
                .multilineTextAlignment(.center)
                .padding()
            } else {
                ProgressView().tint(.white).controlSize(.large)
            }
        }
        .overlay(alignment: .topTrailing) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .bold))
            }
            .buttonStyle(RoundIconButtonStyle(background: StillsColor.photoOverlay, foreground: .white))
            .padding(16)
            .accessibilityLabel("Close video")
        }
        .overlay(alignment: .topLeading) {
            if let title {
                Text(title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(StillsColor.photoOverlay))
                    .padding(16)
            }
        }
        .task {
            guard let url = await importController?.videoURL(for: recipe) else {
                failed = true
                return
            }
            await box.configure(url: url, start: start, end: end)
            player = box.player
        }
        .onDisappear {
            box.teardown()
            player = nil
        }
    }
}
#endif
