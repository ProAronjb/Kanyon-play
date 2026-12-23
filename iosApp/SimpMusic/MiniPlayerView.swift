import SwiftUI

struct MiniPlayerView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if let track = state.currentTrack {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    TrackArtworkView(urlString: track.thumbnailUrl, isVideo: false)
                        .frame(width: 42, height: 42)
                        .background(Color.black.opacity(0.25))
                        .cornerRadius(4)
                        .clipped()

                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(KanyonPalette.primaryText(scheme))
                            .lineLimit(1)

                        Text(track.artist)
                            .font(.caption)
                            .foregroundColor(KanyonPalette.secondaryText(scheme))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    Button {
                        state.toggleLike(for: track)
                    } label: {
                        Image(systemName: track.isLiked ? "heart.fill" : "heart")
                            .font(.system(size: 18))
                            .foregroundColor(track.isLiked ? .green : KanyonPalette.primaryText(scheme))
                            .frame(width: 34, height: 34)
                    }
                    .buttonStyle(.plain)

                    Button {
                        state.togglePlayPause()
                    } label: {
                        Image(systemName: state.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 19))
                            .foregroundColor(KanyonPalette.primaryText(scheme))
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
                            .fill(KanyonPalette.secondaryText(scheme).opacity(0.3))
                        Rectangle()
                            .fill(KanyonPalette.primaryText(scheme))
                            .frame(width: geo.size.width * progress)
                    }
                }
                .frame(height: 2)
            }
            .background(KanyonPalette.surface(scheme))
            .cornerRadius(8)
            .padding(.horizontal, 8)
            .padding(.bottom, 4)
            .contentShape(Rectangle())
            .onTapGesture {
                state.showNowPlaying = true
            }
        }
    }
}
