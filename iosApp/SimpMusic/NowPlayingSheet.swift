import SwiftUI

private struct ScrollOffsetKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

struct NowPlayingSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var showFullLyrics = false
    @State private var isDraggingSlider = false
    @State private var dragValue: Double = 0
    @State private var showStickyHeader = false
    @State private var dragOffset: CGFloat = 0

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(
                colors: [
                    state.currentPalette.gradientTop,
                    KanyonPalette.darkBackground,
                    KanyonPalette.darkBackground,
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.3), value: state.currentPalette)

            if let track = state.currentTrack {
                GeometryReader { proxy in
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 18) {
                        // Top bar
                        HStack {
                            Button {
                                dismiss()
                            } label: {
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundColor(.white)
                                    .padding(8)
                            }
                            Spacer()
                            Text(state.currentSourceLabel)
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.white)
                                .lineLimit(1)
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
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundColor(.white)
                                    .padding(8)
                            }
                        }
                        .padding(.horizontal, 12)
                        .background(
                            GeometryReader { geo in
                                Color.clear.preference(
                                    key: ScrollOffsetKey.self,
                                    value: geo.frame(in: .named("nowPlayingScroll")).minY
                                )
                            }
                        )

                        // Crisp 720x720 artwork clamped to screen width (shows cached 544x544 immediately on frame 1)
                        let artSize = min(332, max(200, proxy.size.width - 44))
                        let ytFallback = track.id.isEmpty ? track.thumbnailUrl : "https://i.ytimg.com/vi/\(track.id)/hqdefault.jpg"
                        CachedAsyncImage(
                            urlString: track.highResThumbnailUrl,
                            contentMode: track.isVideo ? .fit : .fill,
                            fallbackUrlString: track.thumbnailUrl.isEmpty ? ytFallback : track.thumbnailUrl
                        )
                        .frame(width: artSize, height: artSize)
                        .background(Color.black.opacity(0.25))
                        .cornerRadius(10)
                        .clipped()
                        .padding(.horizontal, 22)
                        .padding(.top, 8)
                        .gesture(
                            DragGesture(minimumDistance: 15)
                                .onChanged { value in
                                    if value.translation.height > 0 {
                                        dragOffset = value.translation.height
                                    }
                                }
                                .onEnded { value in
                                    if value.translation.height > 90 || value.predictedEndTranslation.height > 160 {
                                        dismiss()
                                    } else {
                                        withAnimation(.easeOut(duration: 0.2)) { dragOffset = 0 }
                                    }
                                }
                        )

                        // Title + artist + Like
                        HStack(alignment: .center, spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(track.title)
                                    .font(.title2.bold())
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                Text(track.artist)
                                    .font(.subheadline)
                                    .foregroundColor(Color(white: 0.78))
                                    .lineLimit(1)
                            }
                            Spacer()
                            Button {
                                state.toggleLike(for: track)
                            } label: {
                                Image(systemName: track.isLiked ? "checkmark.circle.fill" : "plus.circle")
                                    .font(.system(size: 28))
                                    .foregroundColor(track.isLiked ? KanyonPalette.spotifyGreen : .white)
                            }
                        }
                        .padding(.horizontal, 22)

                        if let error = state.playbackError {
                            Text(error)
                                .font(.caption)
                                .foregroundColor(.red)
                                .padding(.horizontal, 22)
                        }

                        // Scrubber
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
                            .tint(.white)

                            HStack {
                                Text(formatTime(isDraggingSlider ? dragValue : state.currentTimeSec))
                                Spacer()
                                Text(formatRemaining(elapsed: isDraggingSlider ? dragValue : state.currentTimeSec, total: state.durationSec))
                            }
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(Color(white: 0.72))
                        }
                        .padding(.horizontal, 22)

                        // Main controls
                        HStack {
                            Button { state.toggleShuffle() } label: {
                                Image(systemName: "shuffle")
                                    .font(.system(size: 20))
                                    .foregroundColor(state.isShuffled ? KanyonPalette.spotifyGreen : .white)
                            }
                            Spacer()
                            Button { state.playPrevious() } label: {
                                Image(systemName: "backward.end.fill")
                                    .font(.system(size: 28))
                                    .foregroundColor(.white)
                            }
                            Spacer()
                            Button { state.togglePlayPause() } label: {
                                ZStack {
                                    Circle()
                                        .fill(Color.white)
                                        .frame(width: 66, height: 66)
                                    if state.isBuffering {
                                        ProgressView().tint(.black)
                                    } else {
                                        Image(systemName: state.isPlaying ? "pause.fill" : "play.fill")
                                            .font(.system(size: 28))
                                            .foregroundColor(.black)
                                    }
                                }
                            }
                            Spacer()
                            Button { state.playNext() } label: {
                                Image(systemName: "forward.end.fill")
                                    .font(.system(size: 28))
                                    .foregroundColor(.white)
                            }
                            Spacer()
                            Button { state.cycleRepeat() } label: {
                                let icon = state.repeatMode == .one ? "repeat.1" : "repeat"
                                Image(systemName: icon)
                                    .font(.system(size: 20))
                                    .foregroundColor(state.repeatMode == .off ? .white : KanyonPalette.spotifyGreen)
                            }
                        }
                        .padding(.horizontal, 26)

                        // Share & Queue row
                        HStack {
                            Spacer()
                            Button {
                                // Native share sheet handled in Pass 2
                            } label: {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.system(size: 18))
                                    .foregroundColor(.white)
                            }
                            .padding(.trailing, 20)

                            Button {
                                state.showQueueSheet = true
                            } label: {
                                Image(systemName: "text.line.first.and.arrowtriangle.forward")
                                    .font(.system(size: 18))
                                    .foregroundColor(.white)
                            }
                        }
                        .padding(.horizontal, 24)
                        .padding(.bottom, 6)

                        // Lyrics Preview Card
                        lyricsPreviewCard

                        // Credits card
                        creditsCard(track: track)

                        // About the artist card (below Credits, always visible when artist resolved)
                        if let artist = state.currentArtistBrief {
                            aboutArtistCard(artist)
                        }

                        Spacer(minLength: 32)
                    }
                    .frame(width: proxy.size.width)
                    .padding(.top, 8)
                }
                .coordinateSpace(name: "nowPlayingScroll")
                .onPreferenceChange(ScrollOffsetKey.self) { minY in
                    let shouldPin = minY < -440
                    if shouldPin != showStickyHeader {
                        showStickyHeader = shouldPin
                    }
                }
                }
                .clipped()

                // Sticky compact header on scroll
                if showStickyHeader {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(track.title)
                                .font(.subheadline.bold())
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Text(track.artist)
                                .font(.caption)
                                .foregroundColor(Color(white: 0.78))
                                .lineLimit(1)
                        }
                        Spacer()
                        Button { state.toggleLike(for: track) } label: {
                            Image(systemName: track.isLiked ? "checkmark.circle.fill" : "plus.circle")
                                .font(.system(size: 22))
                                .foregroundColor(track.isLiked ? KanyonPalette.spotifyGreen : .white)
                        }
                        Button { state.togglePlayPause() } label: {
                            Image(systemName: state.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 22))
                                .foregroundColor(.white)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(state.currentPalette.miniPlayerBg)
                }
            }
        }
        .fullScreenCover(isPresented: $showFullLyrics) {
            FullLyricsSheet()
                .environmentObject(state)
        }
        .offset(y: dragOffset)
    }

    private var lyricsPreviewCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Lyrics preview")
                .font(.headline)
                .foregroundColor(.white)

            if state.isLoadingLyrics {
                ProgressView().tint(.white)
            } else if state.lyrics.isEmpty {
                Text("No lyrics available for this track.")
                    .font(.subheadline)
                    .foregroundColor(Color.white.opacity(0.85))
            } else {
                let currentMs = Int64(state.currentTimeSec * 1000)
                let activeIdx = state.lyricsAreSynced
                    ? (state.lyrics.lastIndex(where: { $0.startTimeMs <= currentMs }) ?? 0)
                    : 0
                let slice = Array(state.lyrics.dropFirst(max(0, activeIdx)).prefix(4))

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(slice.enumerated()), id: \.element.id) { idx, line in
                        Text(line.text)
                            .font(.title3.bold())
                            .foregroundColor(idx == 0 ? .black : Color.black.opacity(0.75))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Button {
                    showFullLyrics = true
                } label: {
                    Text("Show lyrics")
                        .font(.subheadline.bold())
                        .foregroundColor(.black)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 9)
                        .background(Color.white)
                        .cornerRadius(20)
                }
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(state.currentPalette.lyricsCardBg)
        .cornerRadius(14)
        .padding(.horizontal, 16)
    }

    private func aboutArtistCard(_ artist: KanyonArtistPageData) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                CachedAsyncImage(urlString: artist.bannerUrl, contentMode: .fill, placeholderIcon: "person.fill")
                    .frame(height: 200)
                    .frame(maxWidth: .infinity)
                    .clipped()

                LinearGradient(
                    colors: [Color.black.opacity(0.5), .clear],
                    startPoint: .top,
                    endPoint: .center
                )
                Text("About the artist")
                    .font(.headline)
                    .foregroundColor(.white)
                    .padding(16)
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(artist.name)
                            .font(.title3.bold())
                            .foregroundColor(.white)
                        if !artist.subscribers.isEmpty {
                            Text("\(artist.subscribers) subscribers")
                                .font(.caption)
                                .foregroundColor(Color(white: 0.72))
                        }
                    }
                    Spacer()
                    let isFollowing = state.isArtistFollowed(artist.id)
                    Button {
                        state.toggleSubscribe(
                            artistId: artist.id,
                            name: artist.name,
                            thumbnailUrl: artist.bannerUrl,
                            currentlySubscribed: isFollowing
                        )
                    } label: {
                        Text(isFollowing ? "Following" : "Follow")
                            .font(.subheadline.bold())
                            .foregroundColor(.white)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 7)
                            .overlay(Capsule().stroke(Color.white.opacity(0.7), lineWidth: 1))
                    }
                }

                if !artist.description.isEmpty {
                    Text(artist.description)
                        .font(.caption)
                        .foregroundColor(Color(white: 0.78))
                        .lineLimit(3)
                }
            }
            .padding(16)
        }
        .background(KanyonPalette.darkSurface)
        .cornerRadius(14)
        .padding(.horizontal, 16)
        .contentShape(Rectangle())
        .onTapGesture {
            state.openArtist(channelId: artist.id)
        }
    }

    private func creditsCard(track: KanyonTrackItem) -> some View {
        let artistNames = track.artist.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return VStack(alignment: .leading, spacing: 14) {
            Text("Credits")
                .font(.headline)
                .foregroundColor(.white)

            ForEach(Array(artistNames.enumerated()), id: \.offset) { idx, name in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name)
                            .font(.subheadline.bold())
                            .foregroundColor(.white)
                        Text(idx == 0 ? "Main Artist" : "Featured Artist")
                            .font(.caption)
                            .foregroundColor(Color(white: 0.72))
                    }
                    Spacer()
                    if idx == 0 && !track.artistId.isEmpty {
                        let isFollowing = state.followedArtists.contains(where: { $0.id == track.artistId }) ||
                            (state.currentArtistBrief?.isSubscribed == true)
                        Button {
                            state.toggleSubscribe(
                                artistId: track.artistId,
                                name: name,
                                thumbnailUrl: track.thumbnailUrl,
                                currentlySubscribed: isFollowing
                            )
                        } label: {
                            Text(isFollowing ? "Following" : "Follow")
                                .font(.caption.bold())
                                .foregroundColor(.white)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 6)
                                .overlay(Capsule().stroke(Color.white.opacity(0.7), lineWidth: 1))
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(KanyonPalette.darkSurface)
        .cornerRadius(14)
        .padding(.horizontal, 16)
        .contentShape(Rectangle())
        .onTapGesture {
            let targetId = !track.artistId.isEmpty ? track.artistId : (state.currentArtistBrief?.id ?? "")
            if !targetId.isEmpty {
                state.openArtist(channelId: targetId)
            }
        }
    }

    private func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite && seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private func formatRemaining(elapsed: Double, total: Double) -> String {
        guard total.isFinite && total > 0 else { return "-0:00" }
        let rem = max(0, Int(total - elapsed))
        return String(format: "-%d:%02d", rem / 60, rem % 60)
    }
}

private struct FullLyricsSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            state.currentPalette.lyricsCardBg.ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(8)
                    }
                    Spacer()
                    if let track = state.currentTrack {
                        VStack(spacing: 1) {
                            Text(track.title)
                                .font(.subheadline.bold())
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Text(track.artist)
                                .font(.caption)
                                .foregroundColor(Color.white.opacity(0.75))
                                .lineLimit(1)
                        }
                    }
                    Spacer()
                    Color.clear.frame(width: 34, height: 34)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)

                let currentMs = Int64(state.currentTimeSec * 1000)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        ForEach(state.lyrics) { line in
                            let isActive = state.lyricsAreSynced && currentMs >= line.startTimeMs &&
                                (line.endTimeMs <= 0 || currentMs < line.endTimeMs)
                            Text(line.text)
                                .font(.title2.bold())
                                .foregroundColor(isActive ? .white : Color.black.opacity(0.65))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 16)
                }
            }
        }
    }
}
