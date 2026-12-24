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
                            let total = state.homeSections.count
                            ForEach(Array(state.homeSections.enumerated()), id: \.offset) { idx, section in
                                Group {
                                    if section.isSongListShelf {
                                        songListSection(section)
                                    } else {
                                        carouselSection(section)
                                    }
                                }
                                .onAppear {
                                    if idx >= max(0, total - 2) {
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
                        .padding(.top, 16)
                        .padding(.bottom, 136)
                    }
                }
            }
        }
        .onAppear {
            // Only fetch on first load when empty; keep shelves stable across tab switches.
            if state.homeSections.isEmpty && !state.isLoadingHome {
                state.loadHome()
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

                Button {
                    state.loadHome()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(KanyonPalette.primaryText(scheme))
                        .frame(width: 32, height: 32)
                        .background(KanyonPalette.surface(scheme))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)

                filterChip(title: "All", params: nil)
                filterChip(title: "Music", params: nil)

                ForEach(Array(state.moodChips.prefix(8).enumerated()), id: \.offset) { _, chip in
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

    private func sectionHeader(title: String, strapline: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if !strapline.isEmpty {
                Text(strapline.uppercased())
                    .font(.caption2.weight(.semibold))
                    .foregroundColor(KanyonPalette.secondaryText(scheme))
            }
            Text(title)
                .font(.title3.bold())
                .foregroundColor(KanyonPalette.primaryText(scheme))
        }
        .padding(.horizontal, 16)
    }

    private func songListSection(_ section: KanyonHomeSection) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(title: section.title, strapline: section.strapline)

            let pages = chunkTracks(section.tracks, size: 4)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(Array(pages.enumerated()), id: \.offset) { _, pageTracks in
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(Array(pageTracks.enumerated()), id: \.offset) { _, track in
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
                                        if !track.id.isEmpty {
                                            Button(track.isLiked ? "Unlike" : "Like") {
                                                state.toggleLike(for: track)
                                            }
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
                                    openItem(track, in: section.tracks, sourceLabel: section.title)
                                }
                            }
                        }
                        .frame(width: 312, alignment: .leading)
                    }
                }
                .padding(.leading, 16)
                .padding(.trailing, 16)
            }
            .clipped()
        }
    }

    private func carouselSection(_ section: KanyonHomeSection) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader(title: section.title, strapline: section.strapline)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(Array(section.tracks.enumerated()), id: \.offset) { _, track in
                        Button {
                            openItem(track, in: section.tracks, sourceLabel: section.title)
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

    private func openItem(_ track: KanyonTrackItem, in list: [KanyonTrackItem], sourceLabel: String) {
        if !track.id.isEmpty {
            state.playTrack(track, in: list.filter { !$0.id.isEmpty }, sourceLabel: sourceLabel)
        } else if track.browseId.hasPrefix("UC") {
            state.openArtist(channelId: track.browseId)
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

    private func chunkTracks(_ tracks: [KanyonTrackItem], size: Int) -> [[KanyonTrackItem]] {
        guard size > 0 else { return [] }
        return stride(from: 0, to: tracks.count, by: size).map {
            Array(tracks[$0..<min($0 + size, tracks.count)])
        }
    }
}
