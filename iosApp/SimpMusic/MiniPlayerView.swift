import SwiftUI

struct MiniPlayerView: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        if let track = state.currentTrack {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    CachedAsyncImage(urlString: track.thumbnailUrl, contentMode: .fill)
                        .frame(width: 42, height: 42)
                        .cornerRadius(4)
                        .clipped()

                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)

                        Text(track.artist)
                            .font(.caption)
                            .foregroundColor(Color(white: 0.78))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    Button {
                        state.toggleLike(for: track)
                    } label: {
                        Image(systemName: track.isLiked ? "checkmark.circle.fill" : "plus.circle")
                            .font(.system(size: 20))
                            .foregroundColor(track.isLiked ? KanyonPalette.spotifyGreen : .white)
                            .frame(width: 34, height: 34)
                    }
                    .buttonStyle(.plain)

                    Button {
                        state.togglePlayPause()
                    } label: {
                        Image(systemName: state.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 20))
                            .foregroundColor(.white)
                            .frame(width: 34, height: 34)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)

                GeometryReader { geo in
                    let progress = state.durationSec > 0 ? min(1, max(0, state.currentTimeSec / state.durationSec)) : 0
                    ZStack(alignment: .leading) {
                        Rectangle()
                            .fill(Color.white.opacity(0.25))
                        Rectangle()
                            .fill(Color.white)
                            .frame(width: geo.size.width * progress)
                    }
                }
                .frame(height: 2)
            }
            .background(state.currentPalette.miniPlayerBg)
            .cornerRadius(8)
            .padding(.horizontal, 8)
            .padding(.bottom, 4)
            .animation(.easeInOut(duration: 0.3), value: state.currentPalette)
            .contentShape(Rectangle())
            .onTapGesture {
                state.showNowPlaying = true
            }
        }
    }
}
