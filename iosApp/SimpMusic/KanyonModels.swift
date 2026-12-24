import SwiftUI
import AVFoundation
import MediaPlayer
import UIKit
import Combine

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

    var uid: String {
        if !id.isEmpty { return "v:\(id)" }
        if !playlistId.isEmpty { return "p:\(playlistId)" }
        if !browseId.isEmpty { return "b:\(browseId)" }
        return "t:\(title)|\(artist)"
    }

    nonisolated init(
        id: String,
        title: String,
        artist: String,
        artistId: String,
        album: String,
        thumbnailUrl: String,
        highResThumbnailUrl: String,
        durationSeconds: Int,
        isVideo: Bool,
        isLiked: Bool,
        isExplicit: Bool,
        browseId: String,
        playlistId: String
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.artistId = artistId
        self.album = album
        self.thumbnailUrl = thumbnailUrl
        self.highResThumbnailUrl = highResThumbnailUrl.isEmpty ? thumbnailUrl : highResThumbnailUrl
        self.durationSeconds = durationSeconds
        self.isVideo = isVideo
        self.isLiked = isLiked
        self.isExplicit = isExplicit
        self.browseId = browseId
        self.playlistId = playlistId
    }
}

struct KanyonHomeSection: Identifiable, Sendable {
    let id: String
    let title: String
    let strapline: String
    let isSongListShelf: Bool
    let tracks: [KanyonTrackItem]

    nonisolated init(
        id: String,
        title: String,
        strapline: String = "",
        isSongListShelf: Bool = false,
        tracks: [KanyonTrackItem]
    ) {
        self.id = id
        self.title = title
        self.strapline = strapline
        self.isSongListShelf = isSongListShelf
        self.tracks = tracks
    }
}

struct KanyonArtistItem: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let thumbnailUrl: String
    let subscribers: String
    var isSubscribed: Bool

    nonisolated init(id: String, name: String, thumbnailUrl: String, subscribers: String, isSubscribed: Bool) {
        self.id = id
        self.name = name
        self.thumbnailUrl = thumbnailUrl
        self.subscribers = subscribers
        self.isSubscribed = isSubscribed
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
}

struct KanyonMoodChip: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let params: String
    let colorHex: UInt32

    nonisolated init(id: String, title: String, params: String, colorHex: UInt32) {
        self.id = id
        self.title = title
        self.params = params
        self.colorHex = colorHex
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

    nonisolated init(name: String, email: String, avatarUrl: String) {
        self.name = name
        self.email = email
        self.avatarUrl = avatarUrl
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

    nonisolated init(
        id: String,
        name: String,
        bannerUrl: String,
        subscribers: String,
        description: String,
        isSubscribed: Bool,
        topSongs: [KanyonTrackItem],
        albums: [KanyonPlaylistItem],
        videos: [KanyonTrackItem],
        relatedArtists: [KanyonArtistItem]
    ) {
        self.id = id
        self.name = name
        self.bannerUrl = bannerUrl
        self.subscribers = subscribers
        self.description = description
        self.isSubscribed = isSubscribed
        self.topSongs = topSongs
        self.albums = albums
        self.videos = videos
        self.relatedArtists = relatedArtists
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
    @Published var audioQuality: AudioQuality {
        didSet { UserDefaults.standard.set(audioQuality.rawValue, forKey: "kanyon.audioQuality") }
    }
    @Published var contentCountry: String {
        didSet { UserDefaults.standard.set(contentCountry, forKey: "kanyon.contentCountry") }
    }
    @Published var webLoginMode: YouTubeWebMode = .switchAccount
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

    @Published var authChecked = false
    @Published var isYouTubeLoggedIn = false
    @Published var account: KanyonAccountInfo?
    @Published var brandAccounts: [KanyonAccountItem] = []
    @Published var isLoadingAccounts = false
    @Published var accountsError: String?
    @Published var showAccountPicker = false
    @Published var showWebAccountSwitch = false
    @Published var isSyncingLibrary = false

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

    let webAudioEngine = KanyonWebAudioEngine()
    private var extrasTask: Task<Void, Never>?
    private var artworkTask: Task<Void, Never>?
    private var searchTask: Task<Void, Never>?
    private var isAppInBackground = false
    private var lastArtworkImage: UIImage?

    init() {
        let saved = UserDefaults.standard.string(forKey: "kanyon.themeMode") ?? ThemeMode.dark.rawValue
        self.themeMode = ThemeMode(rawValue: saved) ?? .dark
        let savedQ = UserDefaults.standard.string(forKey: "kanyon.audioQuality") ?? AudioQuality.medium.rawValue
        self.audioQuality = AudioQuality(rawValue: savedQ) ?? .medium
        self.contentCountry = UserDefaults.standard.string(forKey: "kanyon.contentCountry") ?? "IN"
        configureAudioSession()
        setupWebAudioCallbacks()
        YouTubeMusicAPI.shared.prewarmVisitorData()
        webAudioEngine.prewarm()
        setupRemoteCommands()
        checkAuth()
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
        } catch {
            AppDiagnosticsLog.shared.log("Audio", "AVAudioSession activation warning: \(error.localizedDescription)")
        }
    }

    private func setupWebAudioCallbacks() {
        webAudioEngine.onTimeUpdate = { [weak self] currentTime, duration in
            guard let self else { return }
            guard self.currentTrack != nil else { return }
            if currentTime.isFinite && currentTime >= 0 {
                self.currentTimeSec = currentTime
            }
            if duration.isFinite && duration > 0 {
                self.durationSec = duration
            }
            if !self.isAppInBackground {
                self.updateNowPlayingInfo()
            }
        }

        webAudioEngine.onStateChange = { [weak self] state in
            guard let self else { return }
            switch state {
            case .playing:
                self.isPlaying = true
                self.isBuffering = false
                self.playbackError = nil
            case .buffering:
                self.isBuffering = true
            case .paused:
                self.isPlaying = false
                self.isBuffering = false
            case .ended:
                self.isPlaying = false
                self.isBuffering = false
            case .unstarted, .cued:
                break
            }
            self.updateNowPlayingInfo()
        }

        webAudioEngine.onTrackEnded = { [weak self] in
            self?.handleTrackEnded()
        }

        webAudioEngine.onError = { [weak self] message in
            guard let self else { return }
            self.isBuffering = false
            self.isPlaying = false
            self.playbackError = message
            self.updateNowPlayingInfo()
        }
    }

    func setSceneActive(_ active: Bool) {
        isAppInBackground = !active
    }

    func openArtist(channelId: String) {
        let cleaned = channelId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }
        showNowPlaying = false
        showProfileDrawer = false
        activePlaylist = nil
        activeArtistId = cleaned
    }

    func openPlaylist(_ item: KanyonPlaylistItem) {
        showNowPlaying = false
        showProfileDrawer = false
        activeArtistId = nil
        activePlaylist = item
    }

    func openLikedSongs() {
        showProfileDrawer = false
        activeArtistId = nil
        activePlaylist = KanyonPlaylistItem(
            id: "__liked__",
            title: "Liked Songs",
            author: account?.name ?? "You",
            thumbnailUrl: "",
            itemCount: "\(likedSongs.count) songs",
            isAlbum: false
        )
    }

    func closeOverlays() {
        activeArtistId = nil
        activePlaylist = nil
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

    func clearUpNext() {
        guard let current = currentTrack else {
            queue = []
            currentIndex = -1
            return
        }
        queue = [current]
        currentIndex = 0
    }

    // MARK: Auth

    func checkAuth() {
        let logged = YouTubeMusicAPI.shared.isLoggedIn
        self.isYouTubeLoggedIn = logged
        self.authChecked = true
        if logged {
            syncAllFromYouTubeMusic()
        }
    }

    func handleYouTubeLogin(cookie: String) {
        YouTubeMusicAPI.shared.saveCookie(cookie)
        self.isYouTubeLoggedIn = true
        self.authChecked = true
        webAudioEngine.reloadSession()
        Task { [weak self] in
            guard let self else { return }
            let webJSON = await self.webAudioEngine.fetchAccountsViaWebView()
            let accounts = await YouTubeMusicAPI.shared.fetchBrandAccounts(webViewJSONText: webJSON)
            self.brandAccounts = accounts
            if accounts.count >= 2 {
                self.showAccountPicker = true
            } else {
                if let only = accounts.first {
                    YouTubeMusicAPI.shared.saveSelectedPageId(only.id)
                    YouTubeMusicAPI.shared.saveAuthUser("\(only.authUserIndex)")
                }
                self.syncAllFromYouTubeMusic()
            }
        }
    }

    func openAccountPicker() {
        showProfileDrawer = false
        showSettings = false
        isLoadingAccounts = true
        accountsError = nil
        showAccountPicker = true
        Task { [weak self] in
            guard let self else { return }
            let webJSON = await self.webAudioEngine.fetchAccountsViaWebView()
            let accounts = await YouTubeMusicAPI.shared.fetchBrandAccounts(webViewJSONText: webJSON)
            self.isLoadingAccounts = false
            self.brandAccounts = accounts
            if accounts.isEmpty {
                self.accountsError = "No Brand Accounts were returned. You can retry or switch inside YouTube Music Web."
            }
        }
    }

    func handleWebAccountSwitch(cookie: String, pageId: String) {
        showWebAccountSwitch = false
        showAccountPicker = false
        if !cookie.isEmpty {
            YouTubeMusicAPI.shared.saveCookie(cookie)
        }
        YouTubeMusicAPI.shared.saveSelectedPageId(pageId)
        homeSections = []
        homeContinuation = nil
        moodChips = []
        likedSongs = []
        userPlaylists = []
        followedArtists = []
        activeArtistId = nil
        activePlaylist = nil
        webAudioEngine.reloadSession()
        syncAllFromYouTubeMusic()
    }

    func switchAccount(to selected: KanyonAccountItem) {
        showAccountPicker = false
        YouTubeMusicAPI.shared.saveSelectedPageId(selected.id)
        YouTubeMusicAPI.shared.saveAuthUser("\(selected.authUserIndex)")
        // Clear in-memory views so YouTube Music is the single source of truth.
        account = KanyonAccountInfo(name: selected.name, email: selected.handle, avatarUrl: selected.avatarUrl)
        homeSections = []
        homeContinuation = nil
        moodChips = []
        likedSongs = []
        userPlaylists = []
        followedArtists = []
        activeArtistId = nil
        activePlaylist = nil
        webAudioEngine.reloadSession()
        syncAllFromYouTubeMusic()
    }

    func syncAllFromYouTubeMusic() {
        isSyncingLibrary = true
        isLoadingHome = true
        isLoadingLibrary = true
        Task { [weak self] in
            async let profileTask = YouTubeMusicAPI.shared.fetchAccountProfile()
            async let homeTask = YouTubeMusicAPI.shared.fetchHome()
            async let libTask = YouTubeMusicAPI.shared.fetchUserLibrary()
            let (profile, page, lib) = await (profileTask, homeTask, libTask)
            guard let self else { return }
            if let profile { self.account = profile }
            self.homeSections = page.sections
            self.homeContinuation = page.continuation
            if !page.moodChips.isEmpty { self.moodChips = page.moodChips }
            if page.sections.isEmpty {
                if let msg = page.errorMessage, !msg.isEmpty {
                    self.homeError = "Could not load home feed (\(msg))."
                } else {
                    self.homeError = "Could not load home feed. Check your connection and retry."
                }
            } else {
                self.homeError = nil
            }
            self.likedSongs = lib.likedSongs
            self.userPlaylists = lib.playlists
            self.followedArtists = lib.artists
            self.isLoadingHome = false
            self.isLoadingLibrary = false
            self.isSyncingLibrary = false
        }
    }

    func logout() {
        extrasTask?.cancel()
        artworkTask?.cancel()
        webAudioEngine.pause()
        isPlaying = false
        isBuffering = false
        currentTrack = nil
        YouTubeMusicAPI.shared.clearCookie()
        webAudioEngine.reloadSession()
        isYouTubeLoggedIn = false
        account = nil
        brandAccounts = []
        showAccountPicker = false
        isSyncingLibrary = false
        homeSections = []
        moodChips = []
        likedSongs = []
        userPlaylists = []
        followedArtists = []
        activeArtistId = nil
        activePlaylist = nil
        showSettings = false
    }

    func loadAccountProfile() {
        Task { [weak self] in
            let info = await YouTubeMusicAPI.shared.fetchAccountProfile()
            guard let self else { return }
            self.account = info
        }
    }

    // MARK: Home & Moods

    func loadHome(params: String? = nil, filterLabel: String = "All") {
        isLoadingHome = true
        homeError = nil
        homeContinuation = nil
        selectedHomeFilter = filterLabel
        Task { [weak self] in
            let page = await YouTubeMusicAPI.shared.fetchHome(params: params)
            guard let self else { return }
            self.isLoadingHome = false
            self.homeSections = page.sections
            self.homeContinuation = page.continuation
            if params == nil && !page.moodChips.isEmpty {
                self.moodChips = page.moodChips
            }
            if page.sections.isEmpty {
                if let msg = page.errorMessage, !msg.isEmpty {
                    self.homeError = "Could not load home feed (\(msg))."
                } else {
                    self.homeError = "Could not load home feed. Check your connection and retry."
                }
            }
        }
    }

    func loadMoreHome() {
        guard !isLoadingMoreHome, let cont = homeContinuation, !cont.isEmpty else { return }
        isLoadingMoreHome = true
        Task { [weak self] in
            let page = await YouTubeMusicAPI.shared.fetchHome(continuation: cont)
            guard let self else { return }
            self.isLoadingMoreHome = false
            self.homeContinuation = page.continuation
            if !page.sections.isEmpty {
                let existingTitles = Set(self.homeSections.map { $0.title.lowercased() })
                let uniqueNew = page.sections.filter { !existingTitles.contains($0.title.lowercased()) }
                self.homeSections.append(contentsOf: uniqueNew)
            }
        }
    }

    // MARK: Parallel Search

    func performSearch(query: String) {
        searchTask?.cancel()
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
        searchTask = Task { [weak self] in
            let result = await YouTubeMusicAPI.shared.search(query: trimmed)
            guard let self, !Task.isCancelled else { return }
            self.isSearching = false
            self.searchArtists = result.artists
            self.searchSongs = result.songs
            self.searchVideos = result.videos
            self.searchAlbums = result.albums
            self.searchPlaylists = result.playlists
            if let msg = result.errorMessage, !msg.isEmpty {
                self.searchError = "Search failed (\(msg))."
            }
        }
    }

    // MARK: Library

    func loadLibrary() {
        isLoadingLibrary = true
        Task { [weak self] in
            let lib = await YouTubeMusicAPI.shared.fetchUserLibrary()
            guard let self else { return }
            self.isLoadingLibrary = false
            self.likedSongs = lib.likedSongs
            self.userPlaylists = lib.playlists
            self.followedArtists = lib.artists
        }
    }

    func createPlaylist(title: String, completion: @escaping @MainActor (Bool) -> Void) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            completion(false)
            return
        }
        Task { [weak self] in
            let id = await YouTubeMusicAPI.shared.createPlaylist(title: trimmed)
            let ok = id != nil
            if ok { self?.loadLibrary() }
            completion(ok)
        }
    }

    func addTrack(_ track: KanyonTrackItem, toPlaylist playlistId: String) {
        Task {
            _ = await YouTubeMusicAPI.shared.addTrackToPlaylist(playlistId: playlistId, videoId: track.id)
        }
    }

    func isArtistFollowed(_ artistId: String) -> Bool {
        guard !artistId.isEmpty else { return false }
        return followedArtists.contains(where: { $0.id == artistId })
            || (currentArtistBrief?.id == artistId && currentArtistBrief?.isSubscribed == true)
    }

    func toggleSubscribe(artistId: String, name: String, thumbnailUrl: String, currentlySubscribed: Bool) {
        let newState = !currentlySubscribed
        if currentArtistBrief?.id == artistId {
            currentArtistBrief?.isSubscribed = newState
        }
        // Optimistically update Library followed artists immediately.
        if newState {
            if !followedArtists.contains(where: { $0.id == artistId }) {
                followedArtists.insert(
                    KanyonArtistItem(
                        id: artistId,
                        name: name,
                        thumbnailUrl: thumbnailUrl,
                        subscribers: currentArtistBrief?.subscribers ?? "",
                        isSubscribed: true
                    ),
                    at: 0
                )
            }
        } else {
            followedArtists.removeAll(where: { $0.id == artistId })
        }

        Task { [weak self] in
            let ok = await YouTubeMusicAPI.shared.toggleSubscribe(channelId: artistId, subscribed: newState)
            guard let self else { return }
            if ok {
                self.loadLibrary()
            } else {
                // Revert optimistic state on network failure.
                if self.currentArtistBrief?.id == artistId {
                    self.currentArtistBrief?.isSubscribed = currentlySubscribed
                }
                self.loadLibrary()
            }
        }
    }

    // MARK: Playback (Instant Tap Switch)

    func playTrack(_ track: KanyonTrackItem, in newQueue: [KanyonTrackItem], sourceLabel: String = "Kanyon Play Radio") {
        queue = newQueue
        currentIndex = newQueue.firstIndex(where: { $0.id == track.id }) ?? 0
        currentSourceLabel = sourceLabel
        startPlayback(of: track)
    }

    private func startPlayback(of track: KanyonTrackItem) {
        // Cancel any previous in-flight requests so rapid tapping never races.
        extrasTask?.cancel()
        artworkTask?.cancel()

        // Instant UI feedback before WebView starts audio.
        currentTrack = track
        playbackError = nil
        isBuffering = true
        isPlaying = false
        currentTimeSec = 0
        durationSec = Double(max(0, track.durationSeconds))
        lyrics = []
        currentArtistBrief = nil
        lastArtworkImage = nil

        if likedSongs.contains(where: { $0.id == track.id }) {
            currentTrack?.isLiked = true
        }

        // Always fetch 720x720 artwork & dynamic palette immediately (even if Now Playing is closed).
        loadArtworkAndPalette(for: track)
        fetchExtras(for: track, durationSec: track.durationSeconds)
        configureAudioSession()
        updateNowPlayingInfo()

        webAudioEngine.loadAndPlay(
            videoId: track.id,
            title: track.title,
            artist: track.artist,
            artworkUrl: track.highResThumbnailUrl
        )
    }

    private func loadArtworkAndPalette(for track: KanyonTrackItem) {
        let trackId = track.id
        let urlString = track.highResThumbnailUrl
        artworkTask = Task { [weak self] in
            if let image = await ImageCache.shared.loadImage(from: urlString) {
                let palette = await ArtworkColorCache.shared.palette(for: trackId, image: image)
                guard let self, !Task.isCancelled, self.currentTrack?.id == trackId else { return }
                self.lastArtworkImage = image
                withAnimation(.easeInOut(duration: 0.3)) {
                    self.currentPalette = palette
                }
                self.updateNowPlayingInfo()
            } else {
                guard let self, !Task.isCancelled, self.currentTrack?.id == trackId else { return }
                withAnimation(.easeInOut(duration: 0.3)) {
                    self.currentPalette = .fallback
                }
            }
        }
    }

    private func fetchExtras(for track: KanyonTrackItem, durationSec: Int) {
        isLoadingLyrics = true
        let trackId = track.id
        let primaryArtist = track.artist.split(separator: ",").first.map { String($0).trimmingCharacters(in: .whitespaces) } ?? track.artist
        extrasTask = Task { [weak self] in
            async let lyricsResult = YouTubeMusicAPI.shared.fetchLyrics(
                title: track.title,
                artist: track.artist,
                durationSec: durationSec
            )
            async let artistResult: KanyonArtistPageData? = {
                if !track.artistId.isEmpty {
                    return await YouTubeMusicAPI.shared.fetchArtistPage(channelId: track.artistId)
                }
                guard !primaryArtist.isEmpty else { return nil }
                let searchRes = await YouTubeMusicAPI.shared.search(query: primaryArtist)
                guard let matched = searchRes.artists.first else { return nil }
                return await YouTubeMusicAPI.shared.fetchArtistPage(channelId: matched.id)
            }()

            let (lrc, artistPage) = await (lyricsResult, artistResult)
            guard let self, !Task.isCancelled, self.currentTrack?.id == trackId else { return }
            self.isLoadingLyrics = false
            self.lyrics = lrc.lines
            self.lyricsAreSynced = lrc.synced
            self.currentArtistBrief = artistPage
        }
    }

    private func handleTrackEnded() {
        switch repeatMode {
        case .one:
            seek(to: 0)
            webAudioEngine.play()
            isPlaying = true
        case .all:
            playNext()
        case .off:
            if currentIndex + 1 < queue.count {
                playNext()
            } else {
                isPlaying = false
                isBuffering = false
                updateNowPlayingInfo()
            }
        }
    }

    func togglePlayPause() {
        guard currentTrack != nil else { return }
        if isPlaying {
            webAudioEngine.pause()
            isPlaying = false
        } else {
            configureAudioSession()
            webAudioEngine.play()
            isPlaying = true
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
            currentIndex = Int.random(in: 0..<queue.count)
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
        webAudioEngine.seek(to: clamped)
        currentTimeSec = clamped
        updateNowPlayingInfo()
    }

    func toggleLike(for track: KanyonTrackItem) {
        let newLiked = !track.isLiked
        if currentTrack?.id == track.id {
            currentTrack?.isLiked = newLiked
        }
        Task { [weak self] in
            _ = await YouTubeMusicAPI.shared.toggleLike(videoId: track.id, liked: newLiked)
            self?.loadLibrary()
        }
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
        commandCenter.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }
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
