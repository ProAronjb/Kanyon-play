import SwiftUI
import KanyonCore

struct PlaylistDetailView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    let item: KanyonPlaylistItem

    @State private var tracks: [KanyonTrackItem] = []
    @State private var palette: TrackColorPalette = .fallback
    @State private var isLoading = true
    @State private var errorMessage: String?

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(
                colors: [
                    palette.gradientTop,
                    KanyonPalette.darkBackground,
                    KanyonPalette.darkBackground,
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(8)
                    }
                    Spacer()
                }
                .padding(.horizontal, 12)

                if isLoading {
                    Spacer()
                    ProgressView().tint(KanyonPalette.spotifyGreen)
                    Spacer()
                } else {
                    GeometryReader { proxy in
                        ScrollView(showsIndicators: false) {
                            VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                Spacer()
                                if item.id == "__liked__" {
                                    ZStack {
                                        LinearGradient(
                                            colors: [
                                                Color(red: 0x45 / 255.0, green: 0x0A / 255.0, blue: 0xF5 / 255.0),
                                                Color(red: 0xC4 / 255.0, green: 0xEF / 255.0, blue: 0xD9 / 255.0),
                                            ],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                        Image(systemName: "heart.fill")
                                            .font(.system(size: 72))
                                            .foregroundColor(.white)
                                    }
                                    .frame(width: 210, height: 210)
                                    .cornerRadius(8)
                                } else {
                                    CachedAsyncImage(urlString: item.thumbnailUrl, contentMode: .fill)
                                        .frame(width: 210, height: 210)
                                        .cornerRadius(8)
                                        .clipped()
                                }
                                Spacer()
                            }
                            .padding(.top, 4)

                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.title)
                                    .font(.title2.bold())
                                    .foregroundColor(.white)
                                Text("\(item.isAlbum ? "Album" : "Playlist") · \(item.author)")
                                    .font(.caption)
                                    .foregroundColor(Color(white: 0.78))
                            }
                            .padding(.horizontal, 16)

                            HStack(spacing: 16) {
                                Text("\(tracks.count) songs")
                                    .font(.caption)
                                    .foregroundColor(Color(white: 0.7))
                                Spacer()
                                Button {
                                    if !tracks.isEmpty {
                                        state.isShuffled = true
                                        let pick = tracks.randomElement() ?? tracks[0]
                                        state.playTrack(pick, in: tracks, sourceLabel: item.title)
                                    }
                                } label: {
                                    Image(systemName: "shuffle")
                                        .font(.system(size: 20))
                                        .foregroundColor(state.isShuffled ? KanyonPalette.spotifyGreen : Color(white: 0.8))
                                }
                                Button {
                                    if let first = tracks.first {
                                        state.isShuffled = false
                                        state.playTrack(first, in: tracks, sourceLabel: item.title)
                                    }
                                } label: {
                                    ZStack {
                                        Circle()
                                            .fill(KanyonPalette.spotifyGreen)
                                            .frame(width: 48, height: 48)
                                        Image(systemName: "play.fill")
                                            .font(.system(size: 20))
                                            .foregroundColor(.black)
                                    }
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.bottom, 6)

                            if let errorMessage {
                                Text(errorMessage)
                                    .font(.subheadline)
                                    .foregroundColor(.gray)
                                    .padding(.horizontal, 16)
                            }

                            ForEach(tracks) { track in
                                HStack(spacing: 12) {
                                    CachedAsyncImage(
                                        urlString: track.thumbnailUrl,
                                        contentMode: track.isVideo ? .fit : .fill
                                    )
                                    .frame(width: 48, height: 48)
                                    .cornerRadius(4)
                                    .clipped()

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(track.title)
                                            .font(.subheadline.weight(.medium))
                                            .foregroundColor(.white)
                                            .lineLimit(1)
                                        Text(track.artist)
                                            .font(.caption)
                                            .foregroundColor(Color(white: 0.72))
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Menu {
                                        Button(track.isLiked ? "Unlike" : "Like") {
                                            state.toggleLike(for: track)
                                        }
                                        if !track.artistId.isEmpty {
                                            Button("Go to Artist") {
                                                dismiss()
                                                state.openArtist(channelId: track.artistId)
                                            }
                                        }
                                    } label: {
                                        Image(systemName: "ellipsis")
                                            .foregroundColor(Color(white: 0.7))
                                            .padding(6)
                                    }
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 3)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    state.playTrack(track, in: tracks, sourceLabel: item.title)
                                }
                            }

                            Spacer(minLength: 80)
                        }
                        .frame(width: proxy.size.width, alignment: .leading)
                    }
                    }
                    .clipped()
                }
            }
        }
        .onAppear {
            loadTracks()
        }
    }

    private func loadTracks() {
        if item.id == "__liked__" {
            tracks = state.likedSongs
            isLoading = false
            return
        }
        isLoading = true
        KanyonCore.shared.fetchPlaylistTracks(playlistId: item.id) { fetched, error in
            let mapped = fetched.map { KanyonTrackItem(from: $0) }
            Task { @MainActor in
                self.tracks = mapped
                self.errorMessage = error
                self.isLoading = false
                if !item.thumbnailUrl.isEmpty,
                   let img = await ImageCache.shared.loadImage(from: item.thumbnailUrl) {
                    self.palette = await ArtworkColorCache.shared.palette(for: "pl-\(item.id)", image: img)
                }
            }
        }
    }
}
