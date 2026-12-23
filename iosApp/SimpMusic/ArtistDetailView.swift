import SwiftUI
import KanyonCore

private struct ArtistScrollOffsetKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

struct ArtistDetailView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    let channelId: String

    @State private var artist: KanyonArtistPageData?
    @State private var palette: TrackColorPalette = .fallback
    @State private var isLoading = true
    @State private var selectedTab: Int = 0 // 0 = Music, 1 = Videos
    @State private var showAllPopular = false
    @State private var showStickyBar = false

    var body: some View {
        ZStack(alignment: .top) {
            KanyonPalette.darkBackground.ignoresSafeArea()

            if isLoading {
                VStack {
                    HStack {
                        backButton
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    Spacer()
                    ProgressView().tint(KanyonPalette.spotifyGreen)
                    Spacer()
                }
            } else if let artist {
                GeometryReader { proxy in
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 0) {
                            heroHeader(artist, width: proxy.size.width)
                            actionRow(artist)
                            tabsRow

                            if selectedTab == 0 {
                                popularSection(artist)
                                if let latest = artist.albums.first {
                                    artistPickSection(artist: artist, release: latest)
                                }
                                if !artist.albums.isEmpty {
                                    popularReleasesSection(artist)
                                }
                                if !artist.relatedArtists.isEmpty {
                                    fansAlsoLikeSection(artist)
                                }
                            } else {
                                videosSection(artist)
                            }

                            Spacer(minLength: 90)
                        }
                        .frame(width: proxy.size.width, alignment: .leading)
                    }
                    .coordinateSpace(name: "artistScroll")
                    .onPreferenceChange(ArtistScrollOffsetKey.self) { minY in
                        let shouldShow = minY < -220
                        if shouldShow != showStickyBar {
                            showStickyBar = shouldShow
                        }
                    }
                    .ignoresSafeArea(edges: .top)
                }
                .clipped()

                // Sticky solid tinted top bar on scroll
                if showStickyBar {
                    HStack {
                        Button { dismiss() } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(width: 36, height: 36)
                        }
                        Spacer()
                        Text(artist.name)
                            .font(.headline)
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Spacer()
                        Color.clear.frame(width: 36, height: 36)
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                    .padding(.bottom, 10)
                    .background(palette.gradientTop.ignoresSafeArea(edges: .top))
                } else {
                    HStack {
                        backButton
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                }
            } else {
                VStack(spacing: 12) {
                    HStack {
                        backButton
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    Spacer()
                    Text("Unable to load artist")
                        .foregroundColor(.gray)
                    Spacer()
                }
            }
        }
        .onAppear {
            loadArtist()
        }
    }

    private var backButton: some View {
        Button { dismiss() } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 36, height: 36)
                .background(Color.black.opacity(0.55))
                .clipShape(Circle())
        }
    }

    private func heroHeader(_ artist: KanyonArtistPageData, width: CGFloat) -> some View {
        ZStack(alignment: .bottomLeading) {
            CachedAsyncImage(urlString: artist.bannerUrl, contentMode: .fill, placeholderIcon: "person.fill")
                .frame(width: width, height: 320)
                .clipped()

            LinearGradient(
                colors: [.clear, Color.black.opacity(0.65), KanyonPalette.darkBackground],
                startPoint: .center,
                endPoint: .bottom
            )
            .frame(height: 160)

            Text(artist.name)
                .font(.system(size: 38, weight: .heavy))
                .foregroundColor(.white)
                .lineLimit(2)
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
        }
        .background(
            GeometryReader { geo in
                Color.clear.preference(
                    key: ArtistScrollOffsetKey.self,
                    value: geo.frame(in: .named("artistScroll")).minY
                )
            }
        )
    }

    private func actionRow(_ artist: KanyonArtistPageData) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if !artist.subscribers.isEmpty {
                Text("\(artist.subscribers) monthly listeners")
                    .font(.caption)
                    .foregroundColor(Color(white: 0.72))
            }

            HStack(spacing: 14) {
                if let thumb = artist.topSongs.first?.thumbnailUrl, !thumb.isEmpty {
                    CachedAsyncImage(urlString: thumb, contentMode: .fill)
                        .frame(width: 32, height: 40)
                        .cornerRadius(5)
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.white.opacity(0.5), lineWidth: 1))
                }

                let isFollowing = artist.isSubscribed || state.followedArtists.contains(where: { $0.id == artist.id })
                Button {
                    state.toggleSubscribe(
                        artistId: artist.id,
                        name: artist.name,
                        thumbnailUrl: artist.bannerUrl,
                        currentlySubscribed: isFollowing
                    )
                    self.artist?.isSubscribed = !isFollowing
                } label: {
                    Text(isFollowing ? "Following" : "Follow")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 7)
                        .overlay(Capsule().stroke(Color.white.opacity(0.75), lineWidth: 1))
                }

                Spacer()

                Button {
                    if !artist.topSongs.isEmpty {
                        state.isShuffled = true
                        let pick = artist.topSongs.randomElement() ?? artist.topSongs[0]
                        state.playTrack(pick, in: artist.topSongs, sourceLabel: artist.name)
                    }
                } label: {
                    Image(systemName: "shuffle")
                        .font(.system(size: 20))
                        .foregroundColor(state.isShuffled ? KanyonPalette.spotifyGreen : Color(white: 0.78))
                }

                Button {
                    if let first = artist.topSongs.first {
                        state.isShuffled = false
                        state.playTrack(first, in: artist.topSongs, sourceLabel: artist.name)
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
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 12)
    }

    private var tabsRow: some View {
        HStack(spacing: 24) {
            tabItem("Music", index: 0)
            tabItem("Videos", index: 1)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }

    private func tabItem(_ title: String, index: Int) -> some View {
        let active = selectedTab == index
        return Button {
            selectedTab = index
        } label: {
            VStack(spacing: 6) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(active ? .white : Color(white: 0.65))
                Rectangle()
                    .fill(active ? KanyonPalette.spotifyGreen : Color.clear)
                    .frame(height: 2)
            }
        }
        .buttonStyle(.plain)
    }

    private func popularSection(_ artist: KanyonArtistPageData) -> some View {
        let list = showAllPopular ? artist.topSongs : Array(artist.topSongs.prefix(5))
        return VStack(alignment: .leading, spacing: 12) {
            Text("Popular")
                .font(.title3.bold())
                .foregroundColor(.white)
                .padding(.horizontal, 16)

            ForEach(Array(list.enumerated()), id: \.element.id) { idx, track in
                HStack(spacing: 12) {
                    Text("\(idx + 1)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundColor(.white)
                        .frame(width: 18, alignment: .center)

                    CachedAsyncImage(urlString: track.thumbnailUrl, contentMode: .fill)
                        .frame(width: 48, height: 48)
                        .cornerRadius(4)
                        .clipped()

                    VStack(alignment: .leading, spacing: 3) {
                        Text(track.title)
                            .font(.subheadline.weight(.medium))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text(track.album.isEmpty ? artist.name : track.album)
                            .font(.caption)
                            .foregroundColor(Color(white: 0.7))
                            .lineLimit(1)
                    }
                    Spacer()

                    Menu {
                        Button(track.isLiked ? "Unlike" : "Like") {
                            state.toggleLike(for: track)
                        }
                        ForEach(state.userPlaylists) { pl in
                            Button("Add to \(pl.title)") {
                                state.addTrack(track, toPlaylist: pl.id)
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .foregroundColor(Color(white: 0.7))
                            .padding(6)
                    }
                }
                .padding(.horizontal, 16)
                .contentShape(Rectangle())
                .onTapGesture {
                    state.playTrack(track, in: artist.topSongs, sourceLabel: artist.name)
                }
            }

            if artist.topSongs.count > 5 {
                HStack {
                    Spacer()
                    Button {
                        showAllPopular.toggle()
                    } label: {
                        Text(showAllPopular ? "Show less" : "See more")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 8)
                            .overlay(Capsule().stroke(Color.white.opacity(0.45), lineWidth: 1))
                    }
                    Spacer()
                }
                .padding(.top, 6)
            }
        }
        .padding(.bottom, 22)
    }

    private func artistPickSection(artist: KanyonArtistPageData, release: KanyonPlaylistItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Artist Pick")
                .font(.title3.bold())
                .foregroundColor(.white)

            Button {
                dismiss()
                state.openPlaylist(release)
            } label: {
                HStack(spacing: 14) {
                    CachedAsyncImage(urlString: release.thumbnailUrl, contentMode: .fill)
                        .frame(width: 82, height: 82)
                        .cornerRadius(6)
                        .clipped()

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            CachedAsyncImage(urlString: artist.bannerUrl, contentMode: .fill, placeholderIcon: "person.fill")
                                .frame(width: 22, height: 22)
                                .clipShape(Circle())
                            Text("Latest from \(artist.name)")
                                .font(.caption)
                                .foregroundColor(.white)
                                .lineLimit(1)
                        }
                        Text(release.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.white)
                            .lineLimit(2)
                        Text(release.isAlbum ? "Album" : "Release")
                            .font(.caption)
                            .foregroundColor(Color(white: 0.7))
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .foregroundColor(Color(white: 0.7))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 22)
    }

    private func popularReleasesSection(_ artist: KanyonArtistPageData) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Popular releases")
                    .font(.title3.bold())
                    .foregroundColor(.white)
                Spacer()
                Text("Show all")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(Color(white: 0.7))
            }
            .padding(.horizontal, 16)

            ForEach(artist.albums.prefix(6)) { album in
                Button {
                    dismiss()
                    state.openPlaylist(album)
                } label: {
                    HStack(spacing: 12) {
                        CachedAsyncImage(urlString: album.thumbnailUrl, contentMode: .fill)
                            .frame(width: 64, height: 64)
                            .cornerRadius(6)
                            .clipped()

                        VStack(alignment: .leading, spacing: 3) {
                            Text(album.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Text("Album · \(album.itemCount)")
                                .font(.caption)
                                .foregroundColor(Color(white: 0.7))
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundColor(Color(white: 0.6))
                    }
                    .padding(.horizontal, 16)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func fansAlsoLikeSection(_ artist: KanyonArtistPageData) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Fans also like")
                .font(.title3.bold())
                .foregroundColor(.white)
                .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(artist.relatedArtists) { rel in
                        Button {
                            state.openArtist(channelId: rel.id)
                        } label: {
                            VStack(spacing: 8) {
                                CachedAsyncImage(urlString: rel.thumbnailUrl, contentMode: .fill, placeholderIcon: "person.fill")
                                    .frame(width: 112, height: 112)
                                    .clipShape(Circle())
                                Text(rel.name)
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(.white)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.center)
                                    .frame(width: 112)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .padding(.top, 22)
    }

    private func videosSection(_ artist: KanyonArtistPageData) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Music Videos")
                .font(.title3.bold())
                .foregroundColor(.white)
                .padding(.horizontal, 16)

            if artist.videos.isEmpty {
                Text("No music videos available")
                    .font(.subheadline)
                    .foregroundColor(.gray)
                    .padding(.horizontal, 16)
            } else {
                ForEach(artist.videos) { video in
                    Button {
                        state.playTrack(video, in: artist.videos, sourceLabel: artist.name)
                    } label: {
                        HStack(spacing: 12) {
                            CachedAsyncImage(urlString: video.thumbnailUrl, contentMode: .fit)
                                .frame(width: 112, height: 63)
                                .background(Color(white: 0.14))
                                .cornerRadius(6)
                                .clipped()
                            VStack(alignment: .leading, spacing: 3) {
                                Text(video.title)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundColor(.white)
                                    .lineLimit(2)
                                Text(video.artist)
                                    .font(.caption)
                                    .foregroundColor(Color(white: 0.7))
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
        }
    }

    private func loadArtist() {
        isLoading = true
        KanyonCore.shared.fetchArtistPage(channelId: channelId) { page in
            let mapped = page.map { KanyonArtistPageData(from: $0) }
            Task { @MainActor in
                self.artist = mapped
                self.isLoading = false
                if let banner = mapped?.bannerUrl, !banner.isEmpty,
                   let img = await ImageCache.shared.loadImage(from: banner) {
                    self.palette = await ArtworkColorCache.shared.palette(for: "artist-\(channelId)", image: img)
                }
            }
        }
    }
}
