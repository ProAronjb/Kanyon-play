import SwiftUI
import AVFoundation

struct NowPlayingSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var showLyrics = false
    @State private var isDraggingSlider = false
    @State private var dragValue: Double = 0

    var body: some View {
        ZStack {
            KanyonPalette.background(scheme).ignoresSafeArea()

            if let track = state.currentTrack {
                VStack(spacing: 18) {
                    HStack {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(KanyonPalette.primaryText(scheme))
                                .padding(8)
                        }
                        Spacer()
                        Button {
                            showLyrics.toggle()
                        } label: {
                            Text(showLyrics ? "Artwork" : "Lyrics")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(KanyonPalette.primaryText(scheme))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(KanyonPalette.surface(scheme))
                                .cornerRadius(14)
                        }
                    }
                    .padding(.horizontal, 12)

                    if showLyrics {
                        lyricsView
                    } else {
                        artworkView(track: track)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(track.title)
                                    .font(.title3.bold())
                                    .foregroundColor(KanyonPalette.primaryText(scheme))
                                    .lineLimit(1)
                                Text(track.artist)
                                    .font(.subheadline)
                                    .foregroundColor(KanyonPalette.secondaryText(scheme))
                                    .lineLimit(1)
                            }
                            Spacer()
                            Button {
                                state.toggleLike(for: track)
                            } label: {
                                Image(systemName: track.isLiked ? "heart.fill" : "heart")
                                    .font(.title3)
                                    .foregroundColor(track.isLiked ? .green : KanyonPalette.primaryText(scheme))
                            }
                        }
                    }
                    .padding(.horizontal, 24)

                    if let error = state.playbackError {
                        Text(error)
                            .font(.caption)
                            .foregroundColor(.red)
                            .padding(.horizontal, 24)
                    }

                    VStack(spacing: 4) {
                        Slider(
                            value: Binding(
                                get: { isDraggingSlider ? dragValue : state.currentTimeSec },
                                set: { dragValue = $0 }
                            ),
                            in: 0...max(1, state.durationSec),
                            onEditingChanged: { editing in
                                isDraggingSlider = editing
                                if !editing {
                                    state.seek(to: dragValue)
                                }
                            }
                        )
                        .tint(KanyonPalette.primaryText(scheme))

                        HStack {
                            Text(formatTime(isDraggingSlider ? dragValue : state.currentTimeSec))
                            Spacer()
                            Text(formatTime(state.durationSec))
                        }
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(KanyonPalette.secondaryText(scheme))
                    }
                    .padding(.horizontal, 24)

                    HStack(spacing: 42) {
                        Button { state.playPrevious() } label: {
                            Image(systemName: "backward.fill")
                                .font(.title2)
                                .foregroundColor(KanyonPalette.primaryText(scheme))
                        }

                        Button { state.togglePlayPause() } label: {
                            if state.isBuffering {
                                ProgressView()
                                    .tint(KanyonPalette.background(scheme))
                                    .frame(width: 64, height: 64)
                                    .background(KanyonPalette.primaryText(scheme))
                                    .clipShape(Circle())
                            } else {
                                Image(systemName: state.isPlaying ? "pause.fill" : "play.fill")
                                    .font(.title)
                                    .foregroundColor(KanyonPalette.background(scheme))
                                    .frame(width: 64, height: 64)
                                    .background(KanyonPalette.primaryText(scheme))
                                    .clipShape(Circle())
                            }
                        }

                        Button { state.playNext() } label: {
                            Image(systemName: "forward.fill")
                                .font(.title2)
                                .foregroundColor(KanyonPalette.primaryText(scheme))
                        }
                    }
                    .padding(.bottom, 28)
                }
                .padding(.top, 10)
            }
        }
    }

    @ViewBuilder
    private func artworkView(track: KanyonTrackItem) -> some View {
        Spacer(minLength: 0)
        if let canvas = state.canvasUrl, let url = URL(string: canvas) {
            CanvasLoopPlayerView(url: url)
                .aspectRatio(9 / 16, contentMode: .fit)
                .frame(maxHeight: 360)
                .cornerRadius(12)
                .padding(.horizontal, 24)
        } else {
            TrackArtworkView(urlString: track.thumbnailUrl, isVideo: track.isVideo)
                .frame(maxWidth: 320, maxHeight: 320)
                .background(KanyonPalette.surface(scheme))
                .cornerRadius(10)
                .clipped()
                .padding(.horizontal, 24)
        }
        Spacer(minLength: 0)
    }

    @ViewBuilder
    private var lyricsView: some View {
        if state.isLoadingLyrics {
            Spacer()
            ProgressView().tint(KanyonPalette.primaryText(scheme))
            Spacer()
        } else if state.lyrics.isEmpty {
            Spacer()
            Text("No lyrics available")
                .font(.subheadline)
                .foregroundColor(KanyonPalette.secondaryText(scheme))
            Spacer()
        } else {
            let currentMs = Int64(state.currentTimeSec * 1000)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(state.lyrics) { line in
                        let isActive = state.lyricsAreSynced && currentMs >= line.startTimeMs &&
                            (line.endTimeMs <= 0 || currentMs < line.endTimeMs)
                        Text(line.text)
                            .font(isActive ? .title3.bold() : .body)
                            .foregroundColor(isActive ? KanyonPalette.primaryText(scheme) : KanyonPalette.secondaryText(scheme))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
            }
        }
    }

    private func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite && seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

private struct CanvasLoopPlayerView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PlayerLayerView {
        let view = PlayerLayerView()
        let item = AVPlayerItem(url: url)
        let queuePlayer = AVQueuePlayer()
        queuePlayer.isMuted = true
        let looper = AVPlayerLooper(player: queuePlayer, templateItem: item)
        context.coordinator.looper = looper
        context.coordinator.player = queuePlayer
        view.playerLayer.player = queuePlayer
        view.playerLayer.videoGravity = .resizeAspectFill
        queuePlayer.play()
        return view
    }

    func updateUIView(_ uiView: PlayerLayerView, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator() }

    static func dismantleUIView(_ uiView: PlayerLayerView, coordinator: Coordinator) {
        coordinator.player?.pause()
        coordinator.player = nil
        coordinator.looper = nil
    }

    final class Coordinator {
        var player: AVQueuePlayer?
        var looper: AVPlayerLooper?
    }

    final class PlayerLayerView: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}
