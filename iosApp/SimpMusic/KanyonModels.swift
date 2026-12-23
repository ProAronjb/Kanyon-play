import SwiftUI
import AVFoundation
import MediaPlayer
import UIKit
import Combine
import KanyonCore

enum ThemeMode: String, CaseIterable, Identifiable, Sendable {
    case system = "system"
    case light = "light"
    case dark = "dark"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "System default"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum RepeatMode: Sendable {
    case off
    case all
    case one
}

enum KanyonTab: String, CaseIterable, Sendable {
    case home
    case search
    case library
}

struct KanyonTrackItem: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let artist: String
    let artistId: String
    let album: String
    let thumbnailUrl: String
    let highResThumbnailUrl: String
    let durationSeconds: Int
    let isVideo: Bool
    var isLiked: Bool
    let isExplicit: Bool
    let browseId: String
    let playlistId: String

    nonisolated init(from k: KanyonTrack) {
        self.id = k.videoId
        self.title = k.title
        self.artist = k.artist
        self.artistId = k.artistId
        self.album = k.album
        self.thumbnailUrl = k.thumbnailUrl
        self.highResThumbnailUrl = k.highResThumbnailUrl.isEmpty ? k.thumbnailUrl : k.highResThumbnailUrl
        self.durationSeconds = Int(k.durationSeconds)
        self.isVideo = k.isVideo
        self.isLiked = k.isLiked
        self.isExplicit = k.isExplicit
        self.browseId = k.browseId
        self.playlistId = k.playlistId
    }

    nonisolated func toKotlin() -> KanyonTrack {
        KanyonTrack(
            videoId: id,
            title: title,
            artist: artist,
            artistId: artistId,
            album: album,
            thumbnailUrl: thumbnailUrl,
            highResThumbnailUrl: highResThumbnailUrl,
            durationSeconds: Int32(durationSeconds),
            isVideo: isVideo,
            isLiked: isLiked,
            isExplicit: isExplicit,
            browseId: browseId,
            playlistId: playlistId
        )
    }
}

struct KanyonHomeSection: Identifiable, Sendable {
    let id: String
    let title: String
    let tracks: [KanyonTrackItem]

    nonisolated init(id: String, title: String, tracks: [KanyonTrackItem]) {
        self.id = id
        self.title = title
        self.tracks = tracks
    }
}

struct KanyonArtistItem: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let thumbnailUrl: String
    let subscribers: String
    var isSubscribed: Bool

    nonisolated init(from k: KanyonArtist) {
        self.id = k.channelId
        self.name = k.name
        self.thumbnailUrl = k.thumbnailUrl
        self.subscribers = k.subscribers
        self.isSubscribed = k.isSubscribed
    }
}

struct KanyonPlaylistItem: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let author: String
    let thumbnailUrl: String
    let itemCount: String
    let isAlbum: Bool

    nonisolated init(id: String, title: String, author: String, thumbnailUrl: String, itemCount: String, isAlbum: Bool) {
        self.id = id
        self.title = title
        self.author = author
        self.thumbnailUrl = thumbnailUrl
        self.itemCount = itemCount
        self.isAlbum = isAlbum
    }

    nonisolated init(from k: KanyonPlaylist) {
        self.id = k.browseId
        self.title = k.title
        self.author = k.author
        self.thumbnailUrl = k.thumbnailUrl
        self.itemCount = k.itemCount
        self.isAlbum = k.isAlbum
    }
}

struct KanyonMoodChip: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let params: String
    let colorHex: UInt32

    nonisolated init(from k: KanyonMoodItem) {
        self.id = "\(k.title)-\(k.params)"
        self.title = k.title
        self.params = k.params
        self.colorHex = UInt32(truncatingIfNeeded: k.stripeColor)
    }
}

struct KanyonAccountInfo: Sendable, Equatable {
    let name: String
    let email: String
    let avatarUrl: String

    var initial: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.first.map { String($0).uppercased() } ?? "A"
    }

    nonisolated init(from k: KanyonAccount) {
        self.name = k.name
        self.email = k.email
        self.avatarUrl = k.avatarUrl
    }
}

struct KanyonArtistPageData: Identifiable, Sendable {
    let id: String
    let name: String
    let bannerUrl: String
    let subscribers: String
    let description: String
    var isSubscribed: Bool
    let topSongs: [KanyonTrackItem]
    let albums: [KanyonPlaylistItem]
    let videos: [KanyonTrackItem]
    let relatedArtists: [KanyonArtistItem]

    nonisolated init(from k: KanyonArtistPage) {
        self.id = k.channelId
        self.name = k.name
        self.bannerUrl = k.bannerUrl
        self.subscribers = k.subscribers
        self.description = k.description
        self.isSubscribed = k.isSubscribed
        self.topSongs = k.topSongs.map { KanyonTrackItem(from: $0) }
        self.albums = k.albums.map { KanyonPlaylistItem(from: $0) }
        self.videos = k.videos.map { KanyonTrackItem(from: $0) }
        self.relatedArtists = k.relatedArtists.map { KanyonArtistItem(from: $0) }
    }
}

struct KanyonLyricItem: Identifiable, Equatable, Sendable {
    let id: Int
    let startTimeMs: Int64
    let endTimeMs: Int64
    let text: String

    nonisolated init(id: Int, startTimeMs: Int64, endTimeMs: Int64, text: String) {
        self.id = id
        self.startTimeMs = startTimeMs
        self.endTimeMs = endTimeMs
        self.text = Self.stripTags(text)
    }

    nonisolated static func stripTags(_ input: String) -> String {
        guard input.contains("<") else { return input }
        let pattern = "<\\d{2}:\\d{2}\\.\\d{2,3}>"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return input }
        let range = NSRange(input.startIndex..., in: input)
        return regex.stringByReplacingMatches(in: input, range: range, withTemplate: "")
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

enum KanyonPalette {
    static let spotifyGreen = Color(red: 0x1E / 255.0, green: 0xD7 / 255.0, blue: 0x60 / 255.0)
    static let darkBackground = Color(red: 0x12 / 255.0, green: 0x12 / 255.0, blue: 0x12 / 255.0)
    static let darkSurface = Color(red: 0x24 / 255.0, green: 0x24 / 255.0, blue: 0x24 / 255.0)
    static let darkCard = Color(red: 0x28 / 255.0, green: 0x28 / 255.0, blue: 0x28 / 255.0)
    static let darkPill = Color(red: 0x2A / 255.0, green: 0x2A / 255.0, blue: 0x2A / 255.0)

    static func background(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? darkBackground : .white
    }

    static func surface(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? darkSurface : Color(red: 0xF0 / 255.0, green: 0xF0 / 255.0, blue: 0xF0 / 255.0)
    }

    static func elevated(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? darkCard : Color(red: 0xE8 / 255.0, green: 0xE8 / 255.0, blue: 0xE8 / 255.0)
    }

    static func primaryText(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? .white : .black
    }

    static func secondaryText(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0xB3 / 255.0, green: 0xB3 / 255.0, blue: 0xB3 / 255.0) : Color(red: 0x5A / 255.0, green: 0x5A / 255.0, blue: 0x5A / 255.0)
    }

    static func divider(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(white: 0.16) : Color(white: 0.88)
    }

    static func fromARGB(_ argb: UInt32) -> Color {
        let r = Double((argb >> 16) & 0xFF) / 255.0
        let g = Double((argb >> 8) & 0xFF) / 255.0
        let b = Double(argb & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b)
    }
}

@MainActor
final class AppState: ObservableObject {
    @Published var themeMode: ThemeMode {
        didSet { UserDefaults.standard.set(themeMode.rawValue, forKey: "kanyon.themeMode") }
    }
    @Published var selectedTab: KanyonTab = .home
    @Published var showCreatePopup = false
    @Published var showCreatePlaylistDialog = false
    @Published var showNowPlaying = false
    @Published var showSettings = false
    @Published var showProfileDrawer = false
    @Published var showProfileView = false
    @Published var showQueueSheet = false
    @Published var focusSearchForArtists = false
    @Published var activeArtistId: String?
    @Published var activePlaylist: KanyonPlaylistItem?
    @Published var onboardingCompleted: Bool {
        didSet { UserDefaults.standard.set(onboardingCompleted, forKey: "kanyon.onboardingCompleted") }
    }

    @Published var authChecked = false
    @Published var isYouTubeLoggedIn = false
    @Published var account: KanyonAccountInfo?

    @Published var homeSections: [KanyonHomeSection] = []
    @Published var homeContinuation: String?
    @Published var isLoadingMoreHome = false
    @Published var moodChips: [KanyonMoodChip] = []
    @Published var selectedHomeFilter: String = "All"
    @Published var isLoadingHome = false
    @Published var homeError: String?

    @Published var searchArtists: [KanyonArtistItem] = []
    @Published var searchSongs: [KanyonTrackItem] = []
    @Published var searchVideos: [KanyonTrackItem] = []
    @Published var searchAlbums: [KanyonPlaylistItem] = []
    @Published var searchPlaylists: [KanyonPlaylistItem] = []
    @Published var isSearching = false
    @Published var searchError: String?

    @Published var likedSongs: [KanyonTrackItem] = []
    @Published var userPlaylists: [KanyonPlaylistItem] = []
    @Published var followedArtists: [KanyonArtistItem] = []
    @Published var isLoadingLibrary = false

    @Published var currentTrack: KanyonTrackItem?
    @Published var currentSourceLabel: String = "Kanyon Play Radio"
    @Published var currentPalette: TrackColorPalette = .fallback
    @Published var queue: [KanyonTrackItem] = []
    @Published var currentIndex: Int = -1
    @Published var isPlaying = false
    @Published var isBuffering = false
    @Published var isShuffled = false
    @Published var repeatMode: RepeatMode = .off
    @Published var currentTimeSec: Double = 0
    @Published var durationSec: Double = 0
    @Published var playbackError: String?

    @Published var lyrics: [KanyonLyricItem] = []
    @Published var lyricsAreSynced = false
    @Published var isLoadingLyrics = false
    @Published var currentArtistBrief: KanyonArtistPageData?

    private var player: AVPlayer?
    private var timeObserverToken: Any?
    private var endObserver: NSObjectProtocol?
    private var statusObservation: NSKeyValueObservation?
    private var isAppInBackground = false
    private var lastArtworkImage: UIImage?

    init() {
        let saved = UserDefaults.standard.string(forKey: "kanyon.themeMode") ?? ThemeMode.dark.rawValue
        self.themeMode = ThemeMode(rawValue: saved) ?? .dark
        self.onboardingCompleted = UserDefaults.standard.bool(forKey: "kanyon.onboardingCompleted")
        setupRemoteCommands()
        checkAuth()
    }

    func completeOnboarding() {
        onboardingCompleted = true
        loadHome()
        loadLibrary()
    }

    func openArtist(channelId: String) {
        let cleaned = channelId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }
        showNowPlaying = false
        showProfileDrawer = false
        activeArtistId = cleaned
    }

    func openPlaylist(_ item: KanyonPlaylistItem) {
        showNowPlaying = false
        showProfileDrawer = false
        activePlaylist = item
    }

    func openLikedSongs() {
        activePlaylist = KanyonPlaylistItem(
            id: "__liked__",
            title: "Liked Songs",
            author: account?.name ?? "You",
            thumbnailUrl: "",
            itemCount: "\(likedSongs.count) songs",
            isAlbum: false
        )
    }

    func jumpToQueueIndex(_ index: Int) {
        guard queue.indices.contains(index) else { return }
        currentIndex = index
        startPlayback(of: queue[index])
    }

    func removeQueueItem(at offsets: IndexSet) {
        let currentId = currentTrack?.id
        queue.remove(atOffsets: offsets)
        if let currentId, let newIdx = queue.firstIndex(where: { $0.id == currentId }) {
            currentIndex = newIdx
        } else if queue.isEmpty {
            currentIndex = -1
        }
    }

    func moveQueueItem(from source: IndexSet, to destination: Int) {
        let currentId = currentTrack?.id
        queue.move(fromOffsets: source, toOffset: destination)
        if let currentId, let newIdx = queue.firstIndex(where: { $0.id == currentId }) {
            currentIndex = newIdx
        }
    }

    func clearUpNext() {
        guard let current = currentTrack else {
            queue = []
            currentIndex = -1
            return
        }
        queue = [current]
        currentIndex = 0
    }

    func setSceneActive(_ active: Bool) {
        isAppInBackground = !active
        if active && isPlaying {
            attachTimeObserver()
        } else if !active {
            detachTimeObserver()
        }
    }

    func checkAuth() {
        KanyonCore.shared.isYouTubeLoggedIn { [weak self] logged in
            let isLogged = logged.boolValue
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isYouTubeLoggedIn = isLogged
                self.authChecked = true
                if isLogged {
                    self.loadAccountProfile()
                    self.loadHome()
                    self.loadMoods()
                    self.loadLibrary()
                }
            }
        }
    }

    func handleYouTubeLogin(cookie: String) {
        KanyonCore.shared.saveYouTubeCookie(cookie: cookie) { [weak self] ok in
            let saved = ok.boolValue
            Task { @MainActor [weak self] in
                guard let self, saved else { return }
                self.isYouTubeLoggedIn = true
                self.authChecked = true
                self.loadAccountProfile()
                self.loadHome()
                self.loadMoods()
                self.loadLibrary()
            }
        }
    }

    func logout() {
        player?.pause()
        isPlaying = false
        currentTrack = nil
        KanyonCore.shared.logoutYouTube { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isYouTubeLoggedIn = false
                self.account = nil
                self.homeSections = []
                self.likedSongs = []
                self.userPlaylists = []
                self.followedArtists = []
                self.showSettings = false
            }
        }
    }

    func loadAccountProfile() {
        KanyonCore.shared.fetchAccountProfile { [weak self] profile in
            let mapped = profile.map { KanyonAccountInfo(from: $0) }
            Task { @MainActor [weak self] in
                self?.account = mapped
            }
        }
    }

    func loadHome(params: String? = nil, filterLabel: String = "All") {
        isLoadingHome = true
        homeError = nil
        homeContinuation = nil
        selectedHomeFilter = filterLabel
        KanyonCore.shared.fetchHome(params: params) { [weak self] page, error in
            let cont = page.continuation
            let mapped = page.sections.enumerated().map { idx, sec in
                KanyonHomeSection(
                    id: "\(idx)-\(sec.title)",
                    title: sec.title,
                    tracks: sec.tracks.map { KanyonTrackItem(from: $0) }
                )
            }
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isLoadingHome = false
                self.homeError = error
                self.homeSections = mapped
                self.homeContinuation = cont
            }
        }
    }

    func loadMoreHome() {
        guard !isLoadingMoreHome, let cont = homeContinuation, !cont.isEmpty else { return }
        isLoadingMoreHome = true
        let startIndex = homeSections.count
        KanyonCore.shared.fetchHomeContinue(continuation: cont) { [weak self] page, _ in
            let nextCont = page.continuation
            let mapped = page.sections.enumerated().map { idx, sec in
                KanyonHomeSection(
                    id: "\(startIndex + idx)-\(sec.title)",
                    title: sec.title,
                    tracks: sec.tracks.map { KanyonTrackItem(from: $0) }
                )
            }
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isLoadingMoreHome = false
                self.homeContinuation = nextCont
                if !mapped.isEmpty {
                    self.homeSections.append(contentsOf: mapped)
                }
            }
        }
    }

    func loadMoods() {
        KanyonCore.shared.fetchMoods { [weak self] moods in
            let mapped = moods.map { KanyonMoodChip(from: $0) }
            Task { @MainActor [weak self] in
                self?.moodChips = mapped
            }
        }
    }

    func performSearch(query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            searchArtists = []
            searchSongs = []
            searchVideos = []
            searchAlbums = []
            searchPlaylists = []
            searchError = nil
            isSearching = false
            return
        }
        isSearching = true
        searchError = nil
        KanyonCore.shared.search(query: trimmed) { [weak self] result, error in
            let artists = result.artists.map { KanyonArtistItem(from: $0) }
            let songs = result.songs.map { KanyonTrackItem(from: $0) }
            let videos = result.videos.map { KanyonTrackItem(from: $0) }
            let albums = result.albums.map { KanyonPlaylistItem(from: $0) }
            let playlists = result.playlists.map { KanyonPlaylistItem(from: $0) }
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isSearching = false
                self.searchError = error
                self.searchArtists = artists
                self.searchSongs = songs
                self.searchVideos = videos
                self.searchAlbums = albums
                self.searchPlaylists = playlists
            }
        }
    }

    func loadLibrary() {
        isLoadingLibrary = true
        KanyonCore.shared.fetchLikedSongs { [weak self] tracks in
            let mapped = tracks.map { KanyonTrackItem(from: $0) }
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isLoadingLibrary = false
                self.likedSongs = mapped
            }
        }
        KanyonCore.shared.fetchUserPlaylists { [weak self] pls in
            let mapped = pls.map { KanyonPlaylistItem(from: $0) }
            Task { @MainActor [weak self] in
                self?.userPlaylists = mapped
            }
        }
        KanyonCore.shared.fetchFollowedArtists { [weak self] artists in
            let mapped = artists.map { KanyonArtistItem(from: $0) }
            Task { @MainActor [weak self] in
                self?.followedArtists = mapped
            }
        }
    }

    func createPlaylist(title: String, completion: @escaping @MainActor (Bool) -> Void) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            completion(false)
            return
        }
        KanyonCore.shared.createYouTubePlaylist(title: trimmed) { [weak self] id, _ in
            let ok = id != nil
            Task { @MainActor [weak self] in
                if ok { self?.loadLibrary() }
                completion(ok)
            }
        }
    }

    func addTrack(_ track: KanyonTrackItem, toPlaylist playlistId: String) {
        KanyonCore.shared.addTrackToYouTubePlaylist(playlistId: playlistId, videoId: track.id) { _ in }
    }

    func toggleSubscribe(artistId: String, name: String, thumbnailUrl: String, currentlySubscribed: Bool) {
        let newState = !currentlySubscribed
        if currentArtistBrief?.id == artistId {
            currentArtistBrief?.isSubscribed = newState
        }
        KanyonCore.shared.toggleSubscribeArtist(
            channelId: artistId,
            name: name,
            thumbnailUrl: thumbnailUrl,
            subscribed: newState
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.loadLibrary()
            }
        }
    }

    func playTrack(_ track: KanyonTrackItem, in newQueue: [KanyonTrackItem], sourceLabel: String = "Kanyon Play Radio") {
        queue = newQueue
        currentIndex = newQueue.firstIndex(where: { $0.id == track.id }) ?? 0
        currentSourceLabel = sourceLabel
        startPlayback(of: track)
    }

    private func startPlayback(of track: KanyonTrackItem) {
        // Immediately reset time/duration so previous track's duration never lingers.
        statusObservation?.invalidate()
        statusObservation = nil
        detachTimeObserver()

        currentTrack = track
        playbackError = nil
        isBuffering = true
        isPlaying = false
        currentTimeSec = 0
        durationSec = 0
        lyrics = []
        currentArtistBrief = nil
        lastArtworkImage = nil

        if likedSongs.contains(where: { $0.id == track.id }) {
            currentTrack?.isLiked = true
        }

        // Load artwork + extract dynamic colors in parallel with stream resolution.
        loadArtworkAndPalette(for: track)
        updateNowPlayingInfo()

        KanyonCore.shared.resolveStreamUrl(videoId: track.id) { [weak self] urlString, ytLengthSec, error in
            let reportedLength = Int(truncating: ytLengthSec)
            Task { @MainActor [weak self] in
                guard let self, self.currentTrack?.id == track.id else { return }
                guard let urlString, let url = URL(string: urlString) else {
                    self.isBuffering = false
                    self.playbackError = error ?? "Unable to play stream"
                    return
                }

                let session = AVAudioSession.sharedInstance()
                try? session.setCategory(.playback, mode: .default)
                try? session.setActive(true)

                let headers: [String: String] = [
                    "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 15_8_8 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/15.8 Mobile/15E148 Safari/604.1",
                    "Referer": "https://music.youtube.com/",
                ]
                let asset = AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
                let item = AVPlayerItem(asset: asset)
                // Fast 1–2s startup on 4G.
                item.preferredForwardBufferDuration = 2.0
                item.canUseNetworkResourcesForLiveStreamingWhilePaused = true

                let expectedSec = reportedLength > 0 ? reportedLength : track.durationSeconds
                if expectedSec > 0 {
                    self.durationSec = Double(expectedSec)
                }

                if let endObserver = self.endObserver {
                    NotificationCenter.default.removeObserver(endObserver)
                }
                self.endObserver = NotificationCenter.default.addObserver(
                    forName: .AVPlayerItemDidPlayToEndTime,
                    object: item,
                    queue: .main
                ) { [weak self] _ in
                    Task { @MainActor in
                        self?.handleTrackEnded()
                    }
                }

                self.statusObservation = item.observe(\.status, options: [.new, .initial]) { [weak self] observed, _ in
                    let status = observed.status
                    let rawDuration = observed.duration.seconds
                    Task { @MainActor [weak self] in
                        guard let self, self.currentTrack?.id == track.id else { return }
                        if status == .readyToPlay {
                            if expectedSec > 0 {
                                // Clamp fake ~2x durations reported by fragmented YouTube MP4s.
                                if rawDuration.isFinite && rawDuration > 0 && rawDuration <= Double(expectedSec) * 1.35 {
                                    self.durationSec = rawDuration
                                } else {
                                    self.durationSec = Double(expectedSec)
                                }
                            } else if rawDuration.isFinite && rawDuration > 0 {
                                self.durationSec = rawDuration
                            }
                            self.isBuffering = false
                            self.updateNowPlayingInfo()
                        } else if status == .failed {
                            self.isBuffering = false
                            self.isPlaying = false
                            self.playbackError = "Playback failed"
                        }
                    }
                }

                if self.player == nil {
                    let p = AVPlayer(playerItem: item)
                    p.automaticallyWaitsToMinimizeStalling = false
                    self.player = p
                } else {
                    self.player?.automaticallyWaitsToMinimizeStalling = false
                    self.player?.replaceCurrentItem(with: item)
                }

                self.player?.play()
                self.isPlaying = true
                self.attachTimeObserver()
                self.updateNowPlayingInfo()
                self.fetchExtras(for: track)
            }
        }
    }

    private func loadArtworkAndPalette(for track: KanyonTrackItem) {
        let trackId = track.id
        let urlString = track.highResThumbnailUrl
        Task { [weak self] in
            if let image = await ImageCache.shared.loadImage(from: urlString) {
                let palette = await ArtworkColorCache.shared.palette(for: trackId, image: image)
                guard let self, self.currentTrack?.id == trackId else { return }
                self.lastArtworkImage = image
                self.currentPalette = palette
                self.updateNowPlayingInfo()
            } else {
                guard let self, self.currentTrack?.id == trackId else { return }
                self.currentPalette = .fallback
            }
        }
    }

    private func fetchExtras(for track: KanyonTrackItem) {
        isLoadingLyrics = true
        KanyonCore.shared.fetchLyrics(
            videoId: track.id,
            title: track.title,
            artist: track.artist,
            durationSeconds: Int32(track.durationSeconds)
        ) { [weak self] lines, synced in
            let isSynced = synced.boolValue
            let mapped = lines.enumerated().map { idx, line in
                KanyonLyricItem(id: idx, startTimeMs: line.startTimeMs, endTimeMs: line.endTimeMs, text: line.text)
            }
            Task { @MainActor [weak self] in
                guard let self, self.currentTrack?.id == track.id else { return }
                self.isLoadingLyrics = false
                self.lyricsAreSynced = isSynced
                self.lyrics = mapped
            }
        }

        if !track.artistId.isEmpty {
            KanyonCore.shared.fetchArtistPage(channelId: track.artistId) { [weak self] page in
                let mapped = page.map { KanyonArtistPageData(from: $0) }
                Task { @MainActor [weak self] in
                    guard let self, self.currentTrack?.id == track.id else { return }
                    self.currentArtistBrief = mapped
                }
            }
        }
    }

    private func handleTrackEnded() {
        switch repeatMode {
        case .one:
            seek(to: 0)
            player?.play()
            isPlaying = true
        case .all:
            playNext()
        case .off:
            if currentIndex + 1 < queue.count {
                playNext()
            } else {
                isPlaying = false
                detachTimeObserver()
                updateNowPlayingInfo()
            }
        }
    }

    func togglePlayPause() {
        guard let player else { return }
        if isPlaying {
            player.pause()
            isPlaying = false
            detachTimeObserver()
        } else {
            try? AVAudioSession.sharedInstance().setActive(true)
            player.play()
            isPlaying = true
            attachTimeObserver()
        }
        updateNowPlayingInfo()
    }

    func toggleShuffle() {
        isShuffled.toggle()
    }

    func cycleRepeat() {
        switch repeatMode {
        case .off: repeatMode = .all
        case .all: repeatMode = .one
        case .one: repeatMode = .off
        }
    }

    func playNext() {
        guard !queue.isEmpty else { return }
        if isShuffled && queue.count > 1 {
            let next = Int.random(in: 0..<queue.count)
            currentIndex = next
        } else {
            currentIndex = (currentIndex + 1) % queue.count
        }
        startPlayback(of: queue[currentIndex])
    }

    func playPrevious() {
        guard !queue.isEmpty else { return }
        if currentTimeSec > 3 {
            seek(to: 0)
            return
        }
        currentIndex = (currentIndex - 1 + queue.count) % queue.count
        startPlayback(of: queue[currentIndex])
    }

    func seek(to seconds: Double) {
        let clamped = max(0, min(seconds, durationSec > 0 ? durationSec : seconds))
        let cmTime = CMTime(seconds: clamped, preferredTimescale: 600)
        player?.seek(to: cmTime)
        currentTimeSec = clamped
        updateNowPlayingInfo()
    }

    func toggleLike(for track: KanyonTrackItem) {
        let newLiked = !track.isLiked
        if currentTrack?.id == track.id {
            currentTrack?.isLiked = newLiked
        }
        KanyonCore.shared.toggleLike(track: track.toKotlin(), liked: newLiked) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.loadLibrary()
            }
        }
    }

    private func attachTimeObserver() {
        detachTimeObserver()
        guard let player, !isAppInBackground else { return }
        let interval = CMTime(seconds: 0.5, preferredTimescale: 600)
        timeObserverToken = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let sec = time.seconds
                if sec.isFinite && sec >= 0 {
                    // Never display time or play past the real clamped duration.
                    if self.durationSec > 0 && sec >= self.durationSec {
                        self.currentTimeSec = self.durationSec
                        self.handleTrackEnded()
                    } else {
                        self.currentTimeSec = sec
                    }
                }
                if self.durationSec <= 0, let dur = self.player?.currentItem?.duration.seconds, dur.isFinite, dur > 0 {
                    self.durationSec = dur
                }
            }
        }
    }

    private func detachTimeObserver() {
        if let token = timeObserverToken, let player {
            player.removeTimeObserver(token)
        }
        timeObserverToken = nil
    }

    private func setupRemoteCommands() {
        let commandCenter = MPRemoteCommandCenter.shared()
        commandCenter.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                if self?.isPlaying == false { self?.togglePlayPause() }
            }
            return .success
        }
        commandCenter.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                if self?.isPlaying == true { self?.togglePlayPause() }
            }
            return .success
        }
        commandCenter.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.playNext() }
            return .success
        }
        commandCenter.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.playPrevious() }
            return .success
        }
        commandCenter.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let posEvent = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            Task { @MainActor in self?.seek(to: posEvent.positionTime) }
            return .success
        }
    }

    private func updateNowPlayingInfo() {
        guard let track = currentTrack else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artist,
            MPMediaItemPropertyAlbumTitle: track.album,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTimeSec,
            MPMediaItemPropertyPlaybackDuration: durationSec > 0 ? durationSec : Double(track.durationSeconds),
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
        if let image = lastArtworkImage {
            let artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
            info[MPMediaItemPropertyArtwork] = artwork
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}
