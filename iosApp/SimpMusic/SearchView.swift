import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var scheme
    @State private var query = ""
    @State private var debounceTask: Task<Void, Never>?

    private let categoryColors: [Color] = [
        Color(red: 0xDC / 255.0, green: 0x14 / 255.0, blue: 0x8C / 255.0),
        Color(red: 0x00 / 255.0, green: 0x64 / 255.0, blue: 0x50 / 255.0),
        Color(red: 0x1E / 255.0, green: 0x32 / 255.0, blue: 0x64 / 255.0),
        Color(red: 0x8D / 255.0, green: 0x00 / 255.0, blue: 0xFF / 255.0),
        Color(red: 0x14 / 255.0, green: 0x8A / 255.0, blue: 0x08 / 255.0),
        Color(red: 0xAF / 255.0, green: 0x28 / 255.0, blue: 0x96 / 255.0),
        Color(red: 0xE8 / 255.0, green: 0x11 / 255.0, blue: 0x5B / 255.0),
        Color(red: 0x47 / 255.0, green: 0x7D / 255.0, blue: 0x95 / 255.0),
    ]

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

                    Text("Search")
                        .font(.title2.bold())
                        .foregroundColor(KanyonPalette.primaryText(scheme))

                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 10)

                // Solid white Spotify-style search bar.
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.black)
                    TextField(
                        state.focusSearchForArtists ? "Search artists..." : "What do you want to listen to?",
                        text: $query
                    )
                    .foregroundColor(.black)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .submitLabel(.search)
                    .onSubmit {
                        debounceTask?.cancel()
                        state.performSearch(query: query)
                    }
                    .onChange(of: query) { newValue in
                        debounceTask?.cancel()
                        debounceTask = Task {
                            try? await Task.sleep(nanoseconds: 350_000_000)
                            if !Task.isCancelled {
                                await MainActor.run {
                                    state.performSearch(query: newValue)
                                }
                            }
                        }
                    }
                    if !query.isEmpty {
                        Button {
                            query = ""
                            state.performSearch(query: "")
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.gray)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(Color.white)
                .cornerRadius(8)
                .padding(.horizontal, 16)
                .padding(.bottom, 12)

                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    browseView
                } else if state.isSearching {
                    Spacer()
                    ProgressView().tint(KanyonPalette.spotifyGreen)
                    Spacer()
                } else if let error = state.searchError {
                    Spacer()
                    Text(error)
                        .font(.subheadline)
                        .foregroundColor(KanyonPalette.secondaryText(scheme))
                    Spacer()
                } else {
                    resultsView
                }
            }
        }
        .onDisappear {
            state.focusSearchForArtists = false
        }
    }

    private var browseView: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
                let items = Array(state.moodChips.prefix(8))

                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { idx, chip in
                        let bg = chip.colorHex != 0 ? KanyonPalette.fromARGB(chip.colorHex) : categoryColors[idx % categoryColors.count]
                        Button {
                            state.loadHome(params: chip.params, filterLabel: chip.title)
                            state.selectedTab = .home
                        } label: {
                            ZStack(alignment: .topLeading) {
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(bg)
                                    .frame(height: 92)

                                HStack {
                                    Text(chip.title)
                                        .font(.headline)
                                        .foregroundColor(.white)
                                        .multilineTextAlignment(.leading)
                                        .padding(12)
                                    Spacer()
                                }

                                RoundedRectangle(cornerRadius: 6)
                                    .fill(Color.white.opacity(0.22))
                                    .frame(width: 58, height: 58)
                                    .rotationEffect(.degrees(22))
                                    .offset(x: 112, y: 26)
                            }
                            .clipped()
                            .cornerRadius(8)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)

                if let sample = state.homeSections.first?.tracks, !sample.isEmpty {
                    Text("Discover something new")
                        .font(.title3.bold())
                        .foregroundColor(KanyonPalette.primaryText(scheme))
                        .padding(.horizontal, 16)

                    let discoverCols = [
                        GridItem(.flexible(), spacing: 10),
                        GridItem(.flexible(), spacing: 10),
                        GridItem(.flexible(), spacing: 10),
                    ]
                    LazyVGrid(columns: discoverCols, spacing: 10) {
                        ForEach(sample.prefix(3)) { track in
                            Button {
                                state.playTrack(track, in: sample, sourceLabel: "Discover")
                            } label: {
                                ZStack(alignment: .bottomLeading) {
                                    CachedAsyncImage(urlString: track.thumbnailUrl, contentMode: .fill)
                                        .frame(height: 156)
                                        .frame(maxWidth: .infinity)
                                        .clipped()
                                    LinearGradient(
                                        colors: [.clear, Color.black.opacity(0.75)],
                                        startPoint: .center,
                                        endPoint: .bottom
                                    )
                                    Text(track.title)
                                        .font(.caption.bold())
                                        .foregroundColor(.white)
                                        .lineLimit(2)
                                        .padding(8)
                                }
                                .cornerRadius(10)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
            .padding(.bottom, 136)
        }
    }

    private var resultsView: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                if !state.searchArtists.isEmpty {
                    Text("Artists")
                        .font(.headline)
                        .foregroundColor(KanyonPalette.primaryText(scheme))
                        .padding(.horizontal, 16)

                    ForEach(state.searchArtists) { artist in
                        HStack(spacing: 12) {
                            HStack(spacing: 12) {
                                CachedAsyncImage(urlString: artist.thumbnailUrl, contentMode: .fill, placeholderIcon: "person.fill")
                                    .frame(width: 52, height: 52)
                                    .clipShape(Circle())
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(artist.name)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(KanyonPalette.primaryText(scheme))
                                    Text("Artist")
                                        .font(.caption)
                                        .foregroundColor(KanyonPalette.secondaryText(scheme))
                                }
                                Spacer()
                            }
                            .contentShape(Rectangle())
                            .onTapGesture {
                                state.openArtist(channelId: artist.id)
                            }
                            Button {
                                state.toggleSubscribe(
                                    artistId: artist.id,
                                    name: artist.name,
                                    thumbnailUrl: artist.thumbnailUrl,
                                    currentlySubscribed: state.followedArtists.contains(where: { $0.id == artist.id })
                                )
                            } label: {
                                let isFollowing = state.followedArtists.contains(where: { $0.id == artist.id })
                                Text(isFollowing ? "Following" : "Follow")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(KanyonPalette.primaryText(scheme))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 6)
                                    .overlay(
                                        Capsule().stroke(KanyonPalette.secondaryText(scheme), lineWidth: 1)
                                    )
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }

                if !state.searchSongs.isEmpty {
                    Text("Songs")
                        .font(.headline)
                        .foregroundColor(KanyonPalette.primaryText(scheme))
                        .padding(.horizontal, 16)

                    ForEach(state.searchSongs) { track in
                        trackRow(track, queue: state.searchSongs)
                    }
                }

                if !state.searchVideos.isEmpty {
                    Text("Videos")
                        .font(.headline)
                        .foregroundColor(KanyonPalette.primaryText(scheme))
                        .padding(.horizontal, 16)

                    ForEach(state.searchVideos) { track in
                        trackRow(track, queue: state.searchVideos)
                    }
                }

                if !state.searchAlbums.isEmpty {
                    Text("Albums")
                        .font(.headline)
                        .foregroundColor(KanyonPalette.primaryText(scheme))
                        .padding(.horizontal, 16)

                    ForEach(state.searchAlbums.prefix(6)) { album in
                        playlistRow(album)
                    }
                }

                if !state.searchPlaylists.isEmpty {
                    Text("Playlists")
                        .font(.headline)
                        .foregroundColor(KanyonPalette.primaryText(scheme))
                        .padding(.horizontal, 16)

                    ForEach(state.searchPlaylists.prefix(6)) { pl in
                        playlistRow(pl)
                    }
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 136)
        }
    }

    private func trackRow(_ track: KanyonTrackItem, queue: [KanyonTrackItem]) -> some View {
        Button {
            state.playTrack(track, in: queue, sourceLabel: "Search")
        } label: {
            HStack(spacing: 12) {
                CachedAsyncImage(
                    urlString: track.thumbnailUrl,
                    contentMode: track.isVideo ? .fit : .fill
                )
                .frame(width: track.isVideo ? 96 : 52, height: track.isVideo ? 54 : 52)
                .background(KanyonPalette.surface(scheme))
                .cornerRadius(4)
                .clipped()

                VStack(alignment: .leading, spacing: 3) {
                    Text(track.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundColor(KanyonPalette.primaryText(scheme))
                        .lineLimit(1)
                    Text(track.artist)
                        .font(.caption)
                        .foregroundColor(KanyonPalette.secondaryText(scheme))
                        .lineLimit(1)
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func playlistRow(_ item: KanyonPlaylistItem) -> some View {
        Button {
            state.openPlaylist(item)
        } label: {
            HStack(spacing: 12) {
                CachedAsyncImage(urlString: item.thumbnailUrl, contentMode: .fill)
                    .frame(width: 52, height: 52)
                    .background(KanyonPalette.surface(scheme))
                    .cornerRadius(4)
                    .clipped()

                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundColor(KanyonPalette.primaryText(scheme))
                        .lineLimit(1)
                    Text("\(item.isAlbum ? "Album" : "Playlist") · \(item.author)")
                        .font(.caption)
                        .foregroundColor(KanyonPalette.secondaryText(scheme))
                        .lineLimit(1)
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
