import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            KanyonPalette.background(scheme).ignoresSafeArea()

            VStack(spacing: 0) {
                topFilterBar

                if state.isLoadingHome && state.homeSections.isEmpty {
                    Spacer()
                    ProgressView()
                        .tint(KanyonPalette.spotifyGreen)
                    Spacer()
                } else if let error = state.homeError, state.homeSections.isEmpty {
                    Spacer()
                    VStack(spacing: 12) {
                        Text(error)
                            .font(.subheadline)
                            .foregroundColor(KanyonPalette.secondaryText(scheme))
                            .multilineTextAlignment(.center)
                        Button("Retry") { state.loadHome() }
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.black)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 10)
                            .background(KanyonPalette.spotifyGreen)
                            .cornerRadius(20)
                    }
                    .padding()
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 26) {
                            if let first = state.homeSections.first {
                                startListeningSection(first)
                            }

                            ForEach(Array(state.homeSections.dropFirst().enumerated()), id: \.element.id) { idx, section in
                                carouselSection(
                                    title: idx == 0 ? "To get you started" : (idx == 1 ? "Based on your recent listening" : section.title),
                                    tracks: section.tracks
                                )
                                .onAppear {
                                    if section.id == state.homeSections.last?.id {
                                        state.loadMoreHome()
                                    }
                                }
                            }

                            if state.isLoadingMoreHome {
                                HStack {
                                    Spacer()
                                    ProgressView().tint(KanyonPalette.spotifyGreen)
                                    Spacer()
                                }
                                .padding(.vertical, 12)
                            }
                        }
                        .padding(.top, 10)
                        .padding(.bottom, 16)
                    }
                }
            }
        }
    }

    private var topFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button {
                    state.showProfileDrawer = true
                } label: {
                    UserAvatarBadge(account: state.account, size: 32)
                }
                .buttonStyle(.plain)

                filterChip(title: "All", params: nil)
                filterChip(title: "Music", params: nil)

                ForEach(state.moodChips.prefix(6)) { chip in
                    filterChip(title: chip.title, params: chip.params)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
    }

    private func filterChip(title: String, params: String?) -> some View {
        let isActive = state.selectedHomeFilter == title
        return Button {
            state.loadHome(params: params, filterLabel: title)
        } label: {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundColor(isActive ? .black : KanyonPalette.primaryText(scheme))
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(isActive ? KanyonPalette.spotifyGreen : KanyonPalette.surface(scheme))
                .cornerRadius(18)
        }
        .buttonStyle(.plain)
    }

    private func startListeningSection(_ section: KanyonHomeSection) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Jump into a session based on your tastes")
                    .font(.caption)
                    .foregroundColor(KanyonPalette.secondaryText(scheme))
                Text("Start listening")
                    .font(.title2.bold())
                    .foregroundColor(KanyonPalette.primaryText(scheme))
            }
            .padding(.horizontal, 16)

            let pages = chunkTracks(section.tracks, size: 3)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(Array(pages.enumerated()), id: \.offset) { _, pageTracks in
                        VStack(spacing: 10) {
                            ForEach(pageTracks) { track in
                                HStack(spacing: 12) {
                                    CachedAsyncImage(
                                        urlString: track.thumbnailUrl,
                                        contentMode: track.isVideo ? .fit : .fill
                                    )
                                    .frame(width: 52, height: 52)
                                    .background(KanyonPalette.surface(scheme))
                                    .cornerRadius(4)
                                    .clipped()

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(track.title)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundColor(KanyonPalette.primaryText(scheme))
                                            .lineLimit(1)
                                        Text(track.artist)
                                            .font(.caption)
                                            .foregroundColor(KanyonPalette.secondaryText(scheme))
                                            .lineLimit(1)
                                    }
                                    Spacer()

                                    Menu {
                                        Button(track.isLiked ? "Unlike" : "Like") {
                                            state.toggleLike(for: track)
                                        }
                                        if !track.artistId.isEmpty {
                                            Button("Go to Artist") {
                                                state.openArtist(channelId: track.artistId)
                                            }
                                        }
                                        ForEach(state.userPlaylists) { pl in
                                            Button("Add to \(pl.title)") {
                                                state.addTrack(track, toPlaylist: pl.id)
                                            }
                                        }
                                    } label: {
                                        Image(systemName: "ellipsis")
                                            .foregroundColor(KanyonPalette.secondaryText(scheme))
                                            .padding(6)
                                    }
                                }
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    if !track.videoId.isEmpty {
                                        state.playTrack(track, in: section.tracks.filter { !$0.videoId.isEmpty }, sourceLabel: "Start listening")
                                    } else if !track.playlistId.isEmpty || !track.browseId.isEmpty {
                                        let targetId = track.playlistId.isEmpty ? track.browseId : track.playlistId
                                        state.openPlaylist(
                                            KanyonPlaylistItem(
                                                id: targetId,
                                                title: track.title,
                                                author: track.artist,
                                                thumbnailUrl: track.thumbnailUrl,
                                                itemCount: "",
                                                isAlbum: targetId.hasPrefix("MPRE")
                                            )
                                        )
                                    }
                                }
                            }
                        }
                        .frame(width: 300)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private func carouselSection(title: String, tracks: [KanyonTrackItem]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.title3.bold())
                .foregroundColor(KanyonPalette.primaryText(scheme))
                .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(tracks) { track in
                        Button {
                            if !track.videoId.isEmpty {
                                state.playTrack(track, in: tracks.filter { !$0.videoId.isEmpty }, sourceLabel: title)
                            } else if !track.playlistId.isEmpty || !track.browseId.isEmpty {
                                let targetId = track.playlistId.isEmpty ? track.browseId : track.playlistId
                                state.openPlaylist(
                                    KanyonPlaylistItem(
                                        id: targetId,
                                        title: track.title,
                                        author: track.artist,
                                        thumbnailUrl: track.thumbnailUrl,
                                        itemCount: "",
                                        isAlbum: targetId.hasPrefix("MPRE")
                                    )
                                )
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 7) {
                                CachedAsyncImage(
                                    urlString: track.thumbnailUrl,
                                    contentMode: track.isVideo ? .fit : .fill
                                )
                                .frame(width: track.isVideo ? 220 : 148, height: track.isVideo ? 124 : 148)
                                .background(KanyonPalette.surface(scheme))
                                .cornerRadius(6)
                                .clipped()

                                Text(track.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(KanyonPalette.primaryText(scheme))
                                    .lineLimit(1)

                                Text(track.artist)
                                    .font(.caption)
                                    .foregroundColor(KanyonPalette.secondaryText(scheme))
                                    .lineLimit(1)
                            }
                            .frame(width: track.isVideo ? 220 : 148, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private func chunkTracks(_ tracks: [KanyonTrackItem], size: Int) -> [[KanyonTrackItem]] {
        guard size > 0 else { return [] }
        return stride(from: 0, to: tracks.count, by: size).map {
            Array(tracks[$0..<min($0 + size, tracks.count)])
        }
    }
}
