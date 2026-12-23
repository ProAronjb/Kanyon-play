import SwiftUI

struct LibraryView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var scheme
    @State private var activeFilter: String = "All"
    @State private var isGrid = false

    var body: some View {
        ZStack {
            KanyonPalette.background(scheme).ignoresSafeArea()

            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Button {
                        state.showProfileDrawer = true
                    } label: {
                        UserAvatarBadge(account: state.account, size: 32)
                    }
                    .buttonStyle(.plain)

                    Text("Your Library")
                        .font(.title2.bold())
                        .foregroundColor(KanyonPalette.primaryText(scheme))

                    Spacer()

                    Button {
                        state.selectedTab = .search
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 20))
                            .foregroundColor(KanyonPalette.primaryText(scheme))
                    }

                    Button {
                        state.showCreatePopup = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 22))
                            .foregroundColor(KanyonPalette.primaryText(scheme))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                HStack(spacing: 8) {
                    filterPill("All")
                    filterPill("Playlists")
                    filterPill("Artists")
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)

                Divider().background(KanyonPalette.divider(scheme))

                HStack {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.caption)
                        Text("Recents")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundColor(KanyonPalette.primaryText(scheme))

                    Spacer()

                    Button {
                        isGrid.toggle()
                    } label: {
                        Image(systemName: isGrid ? "list.bullet" : "square.grid.2x2")
                            .font(.subheadline)
                            .foregroundColor(KanyonPalette.primaryText(scheme))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        if activeFilter != "Artists" {
                            likedSongsRow
                            ForEach(state.userPlaylists) { pl in
                                playlistRow(pl)
                            }
                        }

                        if activeFilter != "Playlists" {
                            ForEach(state.followedArtists) { artist in
                                Button {
                                    state.openArtist(channelId: artist.id)
                                } label: {
                                    HStack(spacing: 12) {
                                        CachedAsyncImage(urlString: artist.thumbnailUrl, contentMode: .fill, placeholderIcon: "person.fill")
                                            .frame(width: 58, height: 58)
                                            .clipShape(Circle())
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(artist.name)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundColor(KanyonPalette.primaryText(scheme))
                                            Text("Artist")
                                                .font(.caption)
                                                .foregroundColor(KanyonPalette.secondaryText(scheme))
                                        }
                                        Spacer()
                                    }
                                    .padding(.horizontal, 16)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }

                            Button {
                                state.focusSearchForArtists = true
                                state.selectedTab = .search
                            } label: {
                                HStack(spacing: 12) {
                                    ZStack {
                                        Circle()
                                            .fill(KanyonPalette.surface(scheme))
                                            .frame(width: 58, height: 58)
                                        Image(systemName: "plus")
                                            .font(.title2)
                                            .foregroundColor(KanyonPalette.primaryText(scheme))
                                    }
                                    Text("Add artists")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(KanyonPalette.primaryText(scheme))
                                    Spacer()
                                }
                                .padding(.horizontal, 16)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.bottom, 136)
                }
            }
        }
        .onAppear {
            state.loadLibrary()
        }
    }

    private func filterPill(_ title: String) -> some View {
        let isActive = activeFilter == title
        return Button {
            activeFilter = title
        } label: {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundColor(isActive ? .black : KanyonPalette.primaryText(scheme))
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(isActive ? KanyonPalette.spotifyGreen : KanyonPalette.surface(scheme))
                .cornerRadius(16)
        }
        .buttonStyle(.plain)
    }

    private var likedSongsRow: some View {
        Button {
            state.openLikedSongs()
        } label: {
            HStack(spacing: 12) {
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
                        .font(.title3)
                        .foregroundColor(.white)
                }
                .frame(width: 58, height: 58)
                .cornerRadius(4)

                VStack(alignment: .leading, spacing: 3) {
                    Text("Liked Songs")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(KanyonPalette.primaryText(scheme))
                    Text("Playlist · \(state.likedSongs.count) songs")
                        .font(.caption)
                        .foregroundColor(KanyonPalette.secondaryText(scheme))
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func playlistRow(_ pl: KanyonPlaylistItem) -> some View {
        Button {
            state.openPlaylist(pl)
        } label: {
            HStack(spacing: 12) {
                CachedAsyncImage(urlString: pl.thumbnailUrl, contentMode: .fill)
                    .frame(width: 58, height: 58)
                    .background(KanyonPalette.surface(scheme))
                    .cornerRadius(4)
                    .clipped()

                VStack(alignment: .leading, spacing: 3) {
                    Text(pl.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(KanyonPalette.primaryText(scheme))
                        .lineLimit(1)
                    Text("Playlist · \(pl.author)")
                        .font(.caption)
                        .foregroundColor(KanyonPalette.secondaryText(scheme))
                        .lineLimit(1)
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
