import SwiftUI
import AVFoundation
import MediaPlayer
import Combine
import KanyonCore

enum ThemeMode: String, CaseIterable, Identifiable {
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

enum KanyonTab: String, CaseIterable {
    case home
    case search
    case library
}

struct KanyonTrackItem: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let artist: String
    let album: String
    let thumbnailUrl: String
    let durationSeconds: Int
    let isVideo: Bool
    var isLiked: Bool
    let isExplicit: Bool

    nonisolated init(from k: KanyonTrack) {
        self.id = k.videoId
        self.title = k.title
        self.artist = k.artist
        self.album = k.album
        self.thumbnailUrl = k.thumbnailUrl
        self.durationSeconds = Int(k.durationSeconds)
        self.isVideo = k.isVideo
        self.isLiked = k.isLiked
        self.isExplicit = k.isExplicit
    }

    nonisolated func toKotlin() -> KanyonTrack {
        KanyonTrack(
            videoId: id,
            title: title,
            artist: artist,
            album: album,
            thumbnailUrl: thumbnailUrl,
            durationSeconds: Int32(durationSeconds),
            isVideo: isVideo,
            isLiked: isLiked,
            isExplicit: isExplicit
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

struct KanyonLyricItem: Identifiable, Equatable, Sendable {
    let id: Int
    let startTimeMs: Int64
    let endTimeMs: Int64
    let text: String

    nonisolated init(id: Int, startTimeMs: Int64, endTimeMs: Int64, text: String) {
        self.id = id
        self.startTimeMs = startTimeMs
        self.endTimeMs = endTimeMs
        self.text = text
    }
}

enum KanyonPalette {
    static func background(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0x12 / 255.0, green: 0x12 / 255.0, blue: 0x12 / 255.0) : .white
    }

    static func surface(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0x24 / 255.0, green: 0x24 / 255.0, blue: 0x24 / 255.0) : Color(red: 0xF0 / 255.0, green: 0xF0 / 255.0, blue: 0xF0 / 255.0)
    }

    static func primaryText(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? .white : .black
    }

    static func secondaryText(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0xB3 / 255.0, green: 0xB3 / 255.0, blue: 0xB3 / 255.0) : Color(red: 0x5A / 255.0, green: 0x5A / 255.0, blue: 0x5A / 255.0)
    }

    static func divider(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(white: 0.18) : Color(white: 0.88)
    }
}

@MainActor
final class AppState: ObservableObject {
    @Published var themeMode: ThemeMode {
        didSet { UserDefaults.standard.set(themeMode.rawValue, forKey: "kanyon.themeMode") }
    }
    @Published var selectedTab: KanyonTab = .home
    @Published var showNowPlaying = false
    @Published var showSettings = false

    @Published var homeSections: [KanyonHomeSection] = []
    @Published var isLoadingHome = false
    @Published var homeError: String?

    @Published var searchSongs: [KanyonTrackItem] = []
    @Published var searchVideos: [KanyonTrackItem] = []
    @Published var isSearching = false
    @Published var searchError: String?

    @Published var likedSongs: [KanyonTrackItem] = []
    @Published var isLoadingLibrary = false

    @Published var currentTrack: KanyonTrackItem?
    @Published var queue: [KanyonTrackItem] = []
    @Published var currentIndex: Int = -1
    @Published var isPlaying = false
    @Published var isBuffering = false
    @Published var currentTimeSec: Double = 0
    @Published var durationSec: Double = 0
    @Published var playbackError: String?

    @Published var lyrics: [KanyonLyricItem] = []
    @Published var lyricsAreSynced = false
    @Published var isLoadingLyrics = false
    @Published var canvasUrl: String?

    @Published var isYouTubeLoggedIn = false
    @Published var isSpotifyLoggedIn = false
    @Published var spotifyLyricsEnabled = false
    @Published var spotifyCanvasEnabled = false

    private var player: AVPlayer?
    private var timeObserverToken: Any?
    private var endObserver: NSObjectProtocol?
    private var isAppInBackground = false

    init() {
        let saved = UserDefaults.standard.string(forKey: "kanyon.themeMode") ?? ThemeMode.dark.rawValue
        self.themeMode = ThemeMode(rawValue: saved) ?? .dark
        setupRemoteCommands()
        refreshAuthState()
    }

    func setSceneActive(_ active: Bool) {
        isAppInBackground = !active
        if active && isPlaying {
            attachTimeObserver()
        } else if !active {
            detachTimeObserver()
        }
    }

    func loadHome() {
        isLoadingHome = true
        homeError = nil
        KanyonCore.shared.fetchHome { [weak self] sections, error in
            let mapped = sections.enumerated().map { idx, sec in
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
            }
        }
    }

    func performSearch(query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            searchSongs = []
            searchVideos = []
            searchError = nil
            isSearching = false
            return
        }
        isSearching = true
        searchError = nil
        KanyonCore.shared.search(query: trimmed) { [weak self] songs, videos, error in
            let mappedSongs = songs.map { KanyonTrackItem(from: $0) }
            let mappedVideos = videos.map { KanyonTrackItem(from: $0) }
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isSearching = false
                self.searchError = error
                self.searchSongs = mappedSongs
                self.searchVideos = mappedVideos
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
    }

    func refreshAuthState() {
        KanyonCore.shared.isYouTubeLoggedIn { [weak self] logged in
            let isLogged = logged.boolValue
            Task { @MainActor [weak self] in
                self?.isYouTubeLoggedIn = isLogged
            }
        }
        KanyonCore.shared.isSpotifyLoggedIn { [weak self] logged in
            let isLogged = logged.boolValue
            Task { @MainActor [weak self] in
                self?.isSpotifyLoggedIn = isLogged
            }
        }
        KanyonCore.shared.getSpotifyPreferences { [weak self] lyricsOn, canvasOn in
            let lyricsEnabled = lyricsOn.boolValue
            let canvasEnabled = canvasOn.boolValue
            Task { @MainActor [weak self] in
                self?.spotifyLyricsEnabled = lyricsEnabled
                self?.spotifyCanvasEnabled = canvasEnabled
            }
        }
    }

    func playTrack(_ track: KanyonTrackItem, in newQueue: [KanyonTrackItem]) {
        queue = newQueue
        currentIndex = newQueue.firstIndex(where: { $0.id == track.id }) ?? 0
        startPlayback(of: track)
    }

    private func startPlayback(of track: KanyonTrackItem) {
        currentTrack = track
        playbackError = nil
        isBuffering = true
        isPlaying = false
        currentTimeSec = 0
        durationSec = Double(track.durationSeconds)
        lyrics = []
        canvasUrl = nil

        // Mark liked state from library cache if present.
        if likedSongs.contains(where: { $0.id == track.id }) {
            currentTrack?.isLiked = true
        }

        updateNowPlayingInfo()

        KanyonCore.shared.resolveStreamUrl(videoId: track.id) { [weak self] urlString, error in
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

                let item = AVPlayerItem(url: url)
                item.preferredForwardBufferDuration = 30.0
                item.canUseNetworkResourcesForLiveStreamingWhilePaused = true

                if let endObserver = self.endObserver {
                    NotificationCenter.default.removeObserver(endObserver)
                }
                self.endObserver = NotificationCenter.default.addObserver(
                    forName: .AVPlayerItemDidPlayToEndTime,
                    object: item,
                    queue: .main
                ) { [weak self] _ in
                    Task { @MainActor in
                        self?.playNext()
                    }
                }

                if self.player == nil {
                    let p = AVPlayer(playerItem: item)
                    p.automaticallyWaitsToMinimizeStalling = true
                    self.player = p
                } else {
                    self.player?.automaticallyWaitsToMinimizeStalling = true
                    self.player?.replaceCurrentItem(with: item)
                }

                self.player?.play()
                self.isBuffering = false
                self.isPlaying = true
                self.attachTimeObserver()
                self.updateNowPlayingInfo()
                self.fetchExtras(for: track)
            }
        }
    }

    private func fetchExtras(for track: KanyonTrackItem) {
        isLoadingLyrics = true
        KanyonCore.shared.fetchLyrics(
            videoId: track.id,
            title: track.title,
            artist: track.artist,
            durationSeconds: Int32(track.durationSeconds),
            useSpotifyLyrics: spotifyLyricsEnabled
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

        if spotifyCanvasEnabled {
            KanyonCore.shared.fetchCanvasUrl(videoId: track.id, durationSeconds: Int32(track.durationSeconds)) { [weak self] url in
                Task { @MainActor [weak self] in
                    guard let self, self.currentTrack?.id == track.id else { return }
                    self.canvasUrl = url
                }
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

    func playNext() {
        guard !queue.isEmpty else { return }
        let next = (currentIndex + 1) % queue.count
        currentIndex = next
        startPlayback(of: queue[next])
    }

    func playPrevious() {
        guard !queue.isEmpty else { return }
        if currentTimeSec > 3 {
            seek(to: 0)
            return
        }
        let prev = (currentIndex - 1 + queue.count) % queue.count
        currentIndex = prev
        startPlayback(of: queue[prev])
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
            Task { @MainActor in
                guard let self else { return }
                let sec = time.seconds
                if sec.isFinite {
                    self.currentTimeSec = sec
                }
                if let dur = self.player?.currentItem?.duration.seconds, dur.isFinite, dur > 0 {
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
        let info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artist,
            MPMediaItemPropertyAlbumTitle: track.album,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTimeSec,
            MPMediaItemPropertyPlaybackDuration: durationSec > 0 ? durationSec : Double(track.durationSeconds),
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}
