import Foundation
import CryptoKit

// MARK: - Lightweight Diagnostics Log (iOS 15.0+ safe, zero disk spam)

nonisolated final class AppDiagnosticsLog: @unchecked Sendable {
    nonisolated static let shared = AppDiagnosticsLog()
    private let lock = NSLock()
    private var entries: [String] = []
    private let maxEntries = 250
    private let formatter: DateFormatter

    nonisolated private init() {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss.SSS"
        self.formatter = df
    }

    nonisolated func log(_ tag: String, _ message: String) {
        lock.lock()
        let ts = formatter.string(from: Date())
        let line = "[\(ts)] \(tag): \(message)"
        entries.append(line)
        if entries.count > maxEntries {
            entries.removeFirst(entries.count - maxEntries)
        }
        lock.unlock()
    }

    nonisolated func exportText() -> String {
        let header = "Kanyon Play v2.8.0 · iOS (Pure Swift)\n"
        lock.lock()
        let body = entries.joined(separator: "\n")
        lock.unlock()
        return body.isEmpty ? "\(header)\nNo log entries recorded yet." : "\(header)\n\(body)"
    }

    nonisolated func clear() {
        lock.lock()
        entries.removeAll()
        lock.unlock()
    }
}

// MARK: - Pure Swift Sendable API Models

struct YTStreamResult: Sendable {
    let url: URL
    let headers: [String: String]
    let durationSeconds: Int
    let clientUsed: String
}

struct YTHomePage: Sendable {
    let sections: [KanyonHomeSection]
    let moodChips: [KanyonMoodChip]
    let continuation: String?
}

struct YTSearchResult: Sendable {
    let artists: [KanyonArtistItem]
    let songs: [KanyonTrackItem]
    let videos: [KanyonTrackItem]
    let albums: [KanyonPlaylistItem]
    let playlists: [KanyonPlaylistItem]
}

struct YTUserLibrary: Sendable {
    let likedSongs: [KanyonTrackItem]
    let playlists: [KanyonPlaylistItem]
    let artists: [KanyonArtistItem]
}

struct YTPlaylistDetail: Sendable {
    let title: String
    let subtitle: String
    let thumbnailUrl: String
    let tracks: [KanyonTrackItem]
}

// MARK: - Pure Native YouTube Music + LRCLIB API Client

nonisolated final class YouTubeMusicAPI: @unchecked Sendable {
    nonisolated static let shared = YouTubeMusicAPI()

    nonisolated private static let cookieKey = "kanyon.ytm.cookie"
    nonisolated private static let origin = "https://music.youtube.com"
    nonisolated private static let webRemixVersion = "1.20250219.01.00"
    nonisolated private static let iosClientVersion = "20.10.4"
    nonisolated private static let iosUserAgent = "com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_1 like Mac OS X;)"
    nonisolated private static let safariUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 15_8_8 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/15.8 Mobile/15E148 Safari/604.1"
    nonisolated private static let androidVrVersion = "1.65.10"
    nonisolated private static let androidVrUserAgent = "com.google.android.apps.youtube.vr.oculus/1.65.10 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip"
    nonisolated private static let tvEmbedVersion = "2.0"
    nonisolated private static let tvEmbedUserAgent = "Mozilla/5.0 (PlayStation 4 11.00) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/11.0 Safari/605.1.15"

    private let lock = NSLock()
    private var cachedCookie: String
    private let session: URLSession

    nonisolated private init() {
        self.cachedCookie = UserDefaults.standard.string(forKey: Self.cookieKey) ?? ""
        let config = URLSessionConfiguration.default
        config.httpMaximumConnectionsPerHost = 6
        config.timeoutIntervalForRequest = 12
        config.timeoutIntervalForResource = 20
        config.urlCache = URLCache(memoryCapacity: 8 * 1024 * 1024, diskCapacity: 40 * 1024 * 1024)
        self.session = URLSession(configuration: config)
    }

    // MARK: Cookie Management

    nonisolated var cookie: String {
        lock.lock()
        defer { lock.unlock() }
        return cachedCookie
    }

    nonisolated var isLoggedIn: Bool {
        let c = cookie
        return !c.isEmpty && (c.contains("SAPISID=") || c.contains("__Secure-3PAPISID=") || c.contains("SID="))
    }

    nonisolated func saveCookie(_ newCookie: String) {
        let trimmed = newCookie.trimmingCharacters(in: .whitespacesAndNewlines)
        lock.lock()
        cachedCookie = trimmed
        lock.unlock()
        UserDefaults.standard.set(trimmed, forKey: Self.cookieKey)
        AppDiagnosticsLog.shared.log("Auth", "Cookie saved (\(trimmed.count) chars)")
    }

    nonisolated func clearCookie() {
        lock.lock()
        cachedCookie = ""
        lock.unlock()
        UserDefaults.standard.removeObject(forKey: Self.cookieKey)
        AppDiagnosticsLog.shared.log("Auth", "Cookie cleared")
    }

    // MARK: SAPISIDHASH Auth Header

    nonisolated private func extractCookieValue(name: String, from cookieHeader: String) -> String? {
        for part in cookieHeader.split(separator: ";") {
            let trimmed = part.trimmingCharacters(in: .whitespaces)
            let prefix = "\(name)="
            if trimmed.hasPrefix(prefix) {
                return String(trimmed.dropFirst(prefix.count))
            }
        }
        return nil
    }

    nonisolated private func makeSAPISIDHash(cookieHeader: String) -> String? {
        guard let sapisid = extractCookieValue(name: "SAPISID", from: cookieHeader)
                ?? extractCookieValue(name: "__Secure-3PAPISID", from: cookieHeader),
              !sapisid.isEmpty else {
            return nil
        }
        let timestamp = Int(Date().timeIntervalSince1970)
        let input = "\(timestamp) \(sapisid) \(Self.origin)"
        let digest = Insecure.SHA1.hash(data: Data(input.utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return "SAPISIDHASH \(timestamp)_\(hex)"
    }

    // MARK: InnerTube Request Helper

    nonisolated private func postJSON(
        endpoint: String,
        body: [String: Any],
        queryItems: [URLQueryItem] = [],
        signedIn: Bool = true,
        userAgent: String = safariUserAgent
    ) async throws -> [String: Any] {
        var components = URLComponents(string: "\(Self.origin)/youtubei/v1/\(endpoint)")!
        if !queryItems.isEmpty {
            components.queryItems = queryItems
        }
        guard let url = components.url else { throw URLError(.badURL) }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue(Self.origin, forHTTPHeaderField: "Origin")
        req.setValue(Self.origin, forHTTPHeaderField: "X-Origin")
        req.setValue("\(Self.origin)/", forHTTPHeaderField: "Referer")
        req.setValue("0", forHTTPHeaderField: "X-Goog-AuthUser")

        if signedIn {
            let c = cookie
            if !c.isEmpty {
                req.setValue(c, forHTTPHeaderField: "Cookie")
                if let auth = makeSAPISIDHash(cookieHeader: c) {
                    req.setValue(auth, forHTTPHeaderField: "Authorization")
                }
            }
        }

        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let start = Date()
        let (data, resp) = try await session.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? -1
        let ms = Int(Date().timeIntervalSince(start) * 1000)
        AppDiagnosticsLog.shared.log("YTM", "\(endpoint) HTTP \(status) (\(ms)ms)")

        guard (200...299).contains(status) else {
            throw URLError(.badServerResponse)
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw URLError(.cannotParseResponse)
        }
        return json
    }

    nonisolated private func webRemixContext() -> [String: Any] {
        [
            "client": [
                "clientName": "WEB_REMIX",
                "clientVersion": Self.webRemixVersion,
                "hl": "en",
                "gl": "IN",
            ]
        ]
    }

    // MARK: Thumbnail Upgrader

    nonisolated static func upgradeThumbnail(_ url: String, size: Int = 544, isVideo: Bool = false) -> String {
        guard !url.isEmpty else { return "" }
        if isVideo {
            if url.contains("/default.jpg") || url.contains("/mqdefault.jpg") {
                return url
                    .replacingOccurrences(of: "/default.jpg", with: "/hqdefault.jpg")
                    .replacingOccurrences(of: "/mqdefault.jpg", with: "/hqdefault.jpg")
            }
            return url
        }
        if url.contains("lh3.googleusercontent.com")
            || url.contains("yt3.googleusercontent.com")
            || url.contains("yt3.ggpht.com") {
            let pattern = "=(w\\d+-h\\d+|s\\d+)[^&\\s]*"
            if let regex = try? NSRegularExpression(pattern: pattern) {
                let range = NSRange(url.startIndex..., in: url)
                let replaced = regex.stringByReplacingMatches(
                    in: url,
                    range: range,
                    withTemplate: "=w\(size)-h\(size)-l90-rj"
                )
                if replaced != url { return replaced }
            }
            if !url.contains("=w") && !url.contains("=s") {
                return "\(url)=w\(size)-h\(size)-l90-rj"
            }
        }
        return url
    }

    nonisolated private static func bestThumb(from dict: [String: Any]?, size: Int = 544, isVideo: Bool = false) -> String {
        guard let thumbs = dict?["thumbnails"] as? [[String: Any]],
              let last = thumbs.last?["url"] as? String else {
            return ""
        }
        return upgradeThumbnail(last, size: size, isVideo: isVideo)
    }

    nonisolated private static func extractText(_ node: Any?) -> String {
        guard let dict = node as? [String: Any] else { return "" }
        if let simple = dict["simpleText"] as? String { return simple }
        if let runs = dict["runs"] as? [[String: Any]] {
            return runs.compactMap { $0["text"] as? String }.joined()
        }
        return ""
    }

    nonisolated private static func parseDuration(_ text: String) -> Int {
        let parts = text.split(separator: ":").compactMap { Int($0) }
        switch parts.count {
        case 2: return parts[0] * 60 + parts[1]
        case 3: return parts[0] * 3600 + parts[1] * 60 + parts[2]
        default: return 0
        }
    }

    // MARK: - Account Profile

    nonisolated func fetchAccountProfile() async -> KanyonAccountInfo? {
        guard isLoggedIn else { return nil }
        do {
            let json = try await postJSON(endpoint: "account/account_menu", body: ["context": webRemixContext()])
            if let actions = json["actions"] as? [[String: Any]] {
                for action in actions {
                    if let popup = action["openPopupAction"] as? [String: Any],
                       let inner = popup["popup"] as? [String: Any],
                       let multi = inner["multiPageMenuRenderer"] as? [String: Any],
                       let header = multi["header"] as? [String: Any],
                       let active = header["activeAccountHeaderRenderer"] as? [String: Any] {
                        let name = Self.extractText(active["accountName"])
                        let email = Self.extractText(active["email"])
                        let photo = Self.bestThumb(from: active["accountPhoto"] as? [String: Any], size: 544)
                        return KanyonAccountInfo(name: name.isEmpty ? "YouTube Music" : name, email: email, avatarUrl: photo)
                    }
                }
            }
        } catch {
            AppDiagnosticsLog.shared.log("Account", "fetchAccountProfile failed: \(error.localizedDescription)")
        }
        return nil
    }

    // MARK: - Home & Moods (with Continuation)

    nonisolated func fetchHome(params: String? = nil, continuation: String? = nil) async -> YTHomePage {
        do {
            var body: [String: Any] = ["context": webRemixContext()]
            var queryItems: [URLQueryItem] = []
            if let continuation, !continuation.isEmpty {
                queryItems = [
                    URLQueryItem(name: "ctoken", value: continuation),
                    URLQueryItem(name: "continuation", value: continuation),
                    URLQueryItem(name: "type", value: "next"),
                ]
            } else {
                body["browseId"] = "FEmusic_home"
                if let params, !params.isEmpty {
                    body["params"] = params
                }
            }

            let json = try await postJSON(endpoint: "browse", body: body, queryItems: queryItems)
            var sections: [KanyonHomeSection] = []
            var moodChips: [KanyonMoodChip] = []
            var nextContinuation: String?

            // Mood chips
            if let chipList = findDict(in: json, key: "chipCloudRenderer"),
               let chips = chipList["chips"] as? [[String: Any]] {
                for chipWrap in chips {
                    guard let chip = chipWrap["chipCloudChipRenderer"] as? [String: Any] else { continue }
                    let title = Self.extractText(chip["text"])
                    let p = (chip["navigationEndpoint"] as? [String: Any])
                        .flatMap { $0["browseEndpoint"] as? [String: Any] }
                        .flatMap { $0["params"] as? String } ?? ""
                    if !title.isEmpty {
                        moodChips.append(KanyonMoodChip(id: "\(title)-\(p)", title: title, params: p, colorHex: 0))
                    }
                }
            }

            // Shelves container
            let sectionList: [String: Any]?
            if let cont = (json["continuationContents"] as? [String: Any])?["sectionListContinuation"] as? [String: Any] {
                sectionList = cont
            } else {
                sectionList = findDict(in: json, key: "sectionListRenderer")
            }

            if let conts = sectionList?["continuations"] as? [[String: Any]],
               let next = (conts.first?["nextContinuationData"] as? [String: Any])?["continuation"] as? String {
                nextContinuation = next
            }

            if let contents = sectionList?["contents"] as? [[String: Any]] {
                for (idx, item) in contents.enumerated() {
                    if let carousel = item["musicCarouselShelfRenderer"] as? [String: Any] {
                        let title = ((carousel["header"] as? [String: Any])?["musicCarouselShelfBasicHeaderRenderer"] as? [String: Any])
                            .map { Self.extractText($0["title"]) } ?? ""
                        let rawItems = carousel["contents"] as? [[String: Any]] ?? []
                        let tracks = rawItems.compactMap { Self.parseShelfItem($0) }
                        if !tracks.isEmpty {
                            sections.append(KanyonHomeSection(id: "\(idx)-\(title)-\(tracks.count)", title: title.isEmpty ? "Recommended" : title, tracks: tracks))
                        }
                    } else if let shelf = item["musicShelfRenderer"] as? [String: Any] {
                        let title = Self.extractText(shelf["title"])
                        let rawItems = shelf["contents"] as? [[String: Any]] ?? []
                        let tracks = rawItems.compactMap { Self.parseShelfItem($0) }
                        if !tracks.isEmpty {
                            sections.append(KanyonHomeSection(id: "s-\(idx)-\(title)", title: title.isEmpty ? "Songs" : title, tracks: tracks))
                        }
                    }
                }
            }

            return YTHomePage(sections: sections, moodChips: moodChips, continuation: nextContinuation)
        } catch {
            AppDiagnosticsLog.shared.log("Home", "fetchHome failed: \(error.localizedDescription)")
            return YTHomePage(sections: [], moodChips: [], continuation: nil)
        }
    }

    // MARK: - Parallel Search

    nonisolated func search(query: String) async -> YTSearchResult {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return YTSearchResult(artists: [], songs: [], videos: [], albums: [], playlists: [])
        }

        async let artistsTask = searchFiltered(query: trimmed, params: "EgWKAQIgAWoKEAkQBRAKEAMQBA%3D%3D")
        async let songsTask = searchFiltered(query: trimmed, params: "EgWKAQIIAWoKEAkQBRAKEAMQBA%3D%3D")
        async let videosTask = searchFiltered(query: trimmed, params: "EgWKAQIQAWoKEAkQBRAKEAMQBA%3D%3D")
        async let albumsTask = searchFiltered(query: trimmed, params: "EgWKAQIYAWoKEAkQBRAKEAMQBA%3D%3D")
        async let playlistsTask = searchFiltered(query: trimmed, params: "EgWKAQIoAWoKEAkQBRAKEAMQBA%3D%3D")

        let (artistsJson, songsJson, videosJson, albumsJson, playlistsJson) = await (
            artistsTask, songsTask, videosTask, albumsTask, playlistsTask
        )

        let artists = Self.extractShelfItems(from: artistsJson).compactMap { Self.parseArtistItem($0) }
        let songs = Self.extractShelfItems(from: songsJson).compactMap { Self.parseListRowTrack($0, forceVideo: false) }
        let videos = Self.extractShelfItems(from: videosJson).compactMap { Self.parseListRowTrack($0, forceVideo: true) }
        let albums = Self.extractShelfItems(from: albumsJson).compactMap { Self.parsePlaylistItem($0, isAlbum: true) }
        let playlists = Self.extractShelfItems(from: playlistsJson).compactMap { Self.parsePlaylistItem($0, isAlbum: false) }

        return YTSearchResult(artists: artists, songs: songs, videos: videos, albums: albums, playlists: playlists)
    }

    nonisolated private func searchFiltered(query: String, params: String) async -> [String: Any]? {
        do {
            return try await postJSON(endpoint: "search", body: [
                "context": webRemixContext(),
                "query": query,
                "params": params,
            ])
        } catch {
            AppDiagnosticsLog.shared.log("Search", "filter \(params.prefix(8)) failed: \(error.localizedDescription)")
            return nil
        }
    }

    // MARK: - Artist Page

    nonisolated func fetchArtistPage(channelId: String) async -> KanyonArtistPageData? {
        guard !channelId.isEmpty else { return nil }
        do {
            let json = try await postJSON(endpoint: "browse", body: [
                "context": webRemixContext(),
                "browseId": channelId,
            ])

            let header = (json["header"] as? [String: Any])?["musicImmersiveHeaderRenderer"] as? [String: Any]
                ?? (json["header"] as? [String: Any])?["musicVisualHeaderRenderer"] as? [String: Any]
                ?? [:]

            let name = Self.extractText(header["title"])
            let description = Self.extractText(header["description"])
            let banner = Self.bestThumb(
                from: ((header["thumbnail"] as? [String: Any])?["musicThumbnailRenderer"] as? [String: Any])?["thumbnail"] as? [String: Any],
                size: 1080
            )
            let subBtn = ((header["subscriptionButton"] as? [String: Any])?["subscribeButtonRenderer"] as? [String: Any])
            let isSubscribed = subBtn?["subscribed"] as? Bool ?? false
            let subscribers = Self.extractText(subBtn?["subscriberCountText"])
                .ifEmpty(Self.extractText(subBtn?["longSubscriberCountText"]))

            var topSongs: [KanyonTrackItem] = []
            var albums: [KanyonPlaylistItem] = []
            var videos: [KanyonTrackItem] = []
            var relatedArtists: [KanyonArtistItem] = []

            if let sectionList = findDict(in: json, key: "sectionListRenderer"),
               let contents = sectionList["contents"] as? [[String: Any]] {
                for entry in contents {
                    if let shelf = entry["musicShelfRenderer"] as? [String: Any] {
                        let rows = shelf["contents"] as? [[String: Any]] ?? []
                        topSongs.append(contentsOf: rows.compactMap { Self.parseListRowTrack($0, forceVideo: false, fallbackArtist: name, fallbackArtistId: channelId) })
                    } else if let carousel = entry["musicCarouselShelfRenderer"] as? [String: Any] {
                        let heading = (((carousel["header"] as? [String: Any])?["musicCarouselShelfBasicHeaderRenderer"] as? [String: Any]).map { Self.extractText($0["title"]) } ?? "").lowercased()
                        let items = carousel["contents"] as? [[String: Any]] ?? []
                        if heading.contains("video") {
                            videos.append(contentsOf: items.compactMap { Self.parseTwoRowTrack($0, forceVideo: true, fallbackArtist: name, fallbackArtistId: channelId) })
                        } else if heading.contains("fans") || heading.contains("similar") || heading.contains("also like") {
                            relatedArtists.append(contentsOf: items.compactMap { Self.parseTwoRowArtist($0) })
                        } else if heading.contains("album") || heading.contains("single") || heading.contains("release") {
                            albums.append(contentsOf: items.compactMap { Self.parseTwoRowPlaylist($0, isAlbum: true, fallbackAuthor: name) })
                        }
                    }
                }
            }

            return KanyonArtistPageData(
                id: channelId,
                name: name.isEmpty ? "Artist" : name,
                bannerUrl: banner,
                subscribers: subscribers,
                description: description,
                isSubscribed: isSubscribed,
                topSongs: topSongs,
                albums: albums,
                videos: videos,
                relatedArtists: relatedArtists
            )
        } catch {
            AppDiagnosticsLog.shared.log("Artist", "fetchArtistPage(\(channelId)) failed: \(error.localizedDescription)")
            return nil
        }
    }

    // MARK: - Playlist / Album Detail

    nonisolated func fetchPlaylistOrAlbum(id: String) async -> YTPlaylistDetail {
        let browseId = (id.hasPrefix("VL") || id.hasPrefix("MPRE") || id.hasPrefix("FE") || id.hasPrefix("OLAK")) ? id : "VL\(id)"
        do {
            let json = try await postJSON(endpoint: "browse", body: [
                "context": webRemixContext(),
                "browseId": browseId,
            ])

            let header = findDict(in: json, key: "musicResponsiveHeaderRenderer")
                ?? findDict(in: json, key: "musicDetailHeaderRenderer")
                ?? [:]

            let title = Self.extractText(header["title"])
            let subtitle = Self.extractText(header["subtitle"])
            let thumb = Self.bestThumb(
                from: ((header["thumbnail"] as? [String: Any])?["musicThumbnailRenderer"] as? [String: Any])?["thumbnail"] as? [String: Any]
                    ?? ((header["thumbnail"] as? [String: Any])?["croppedSquareThumbnailRenderer"] as? [String: Any])?["thumbnail"] as? [String: Any],
                size: 544
            )

            let rows = Self.extractShelfItems(from: json)
            let tracks = rows.compactMap { row -> KanyonTrackItem? in
                guard let t = Self.parseListRowTrack(row, forceVideo: false) else { return nil }
                if t.thumbnailUrl.isEmpty && !thumb.isEmpty {
                    return KanyonTrackItem(
                        id: t.id, title: t.title, artist: t.artist, artistId: t.artistId, album: t.album.isEmpty ? title : t.album,
                        thumbnailUrl: thumb,
                        highResThumbnailUrl: Self.upgradeThumbnail(thumb, size: 720),
                        durationSeconds: t.durationSeconds, isVideo: t.isVideo, isLiked: t.isLiked,
                        isExplicit: t.isExplicit, browseId: t.browseId, playlistId: id
                    )
                }
                return t
            }

            return YTPlaylistDetail(title: title, subtitle: subtitle, thumbnailUrl: thumb, tracks: tracks)
        } catch {
            AppDiagnosticsLog.shared.log("Playlist", "fetchPlaylistOrAlbum(\(id)) failed: \(error.localizedDescription)")
            return YTPlaylistDetail(title: "", subtitle: "", thumbnailUrl: "", tracks: [])
        }
    }

    // MARK: - User Library

    nonisolated func fetchUserLibrary() async -> YTUserLibrary {
        guard isLoggedIn else { return YTUserLibrary(likedSongs: [], playlists: [], artists: []) }

        async let likedTask = browseSilent("FEmusic_liked_videos")
        async let playlistsTask = browseSilent("FEmusic_liked_playlists")
        async let artistsTask = browseSilent("FEmusic_library_corpus_track_artists")

        let (likedJson, playlistsJson, artistsJson) = await (likedTask, playlistsTask, artistsTask)

        let likedSongs = Self.extractShelfItems(from: likedJson).compactMap { Self.parseListRowTrack($0, forceVideo: false) }.map { item in
            var copy = item
            copy.isLiked = true
            return copy
        }
        let playlists = Self.extractShelfItems(from: playlistsJson).compactMap { Self.parseTwoRowPlaylist($0, isAlbum: false, fallbackAuthor: "You") }
        let artists = Self.extractShelfItems(from: artistsJson).compactMap { Self.parseArtistItem($0) }

        return YTUserLibrary(likedSongs: likedSongs, playlists: playlists, artists: artists)
    }

    nonisolated private func browseSilent(_ browseId: String) async -> [String: Any]? {
        try? await postJSON(endpoint: "browse", body: ["context": webRemixContext(), "browseId": browseId])
    }

    // MARK: - Mutations (Like, Subscribe, Create/Add Playlist)

    nonisolated func toggleLike(videoId: String, liked: Bool) async -> Bool {
        let ep = liked ? "like/like" : "like/removelike"
        do {
            _ = try await postJSON(endpoint: ep, body: [
                "context": webRemixContext(),
                "target": ["videoId": videoId],
            ])
            return true
        } catch {
            AppDiagnosticsLog.shared.log("Like", "\(ep) failed: \(error.localizedDescription)")
            return false
        }
    }

    nonisolated func toggleSubscribe(channelId: String, subscribed: Bool) async -> Bool {
        let ep = subscribed ? "subscription/subscribe" : "subscription/unsubscribe"
        do {
            _ = try await postJSON(endpoint: ep, body: [
                "context": webRemixContext(),
                "channelIds": [channelId],
            ])
            return true
        } catch {
            AppDiagnosticsLog.shared.log("Sub", "\(ep) failed: \(error.localizedDescription)")
            return false
        }
    }

    nonisolated func createPlaylist(title: String, description: String = "") async -> String? {
        do {
            let json = try await postJSON(endpoint: "playlist/create", body: [
                "context": webRemixContext(),
                "title": title,
                "description": description,
                "privacyStatus": "PRIVATE",
            ])
            return json["playlistId"] as? String
        } catch {
            AppDiagnosticsLog.shared.log("Playlist", "createPlaylist failed: \(error.localizedDescription)")
            return nil
        }
    }

    nonisolated func addTrackToPlaylist(playlistId: String, videoId: String) async -> Bool {
        let cleanId = playlistId.hasPrefix("VL") ? String(playlistId.dropFirst(2)) : playlistId
        do {
            _ = try await postJSON(endpoint: "browse/edit_playlist", body: [
                "context": webRemixContext(),
                "playlistId": cleanId,
                "actions": [
                    ["action": "ACTION_ADD_VIDEO", "addedVideoId": videoId]
                ],
            ])
            return true
        } catch {
            AppDiagnosticsLog.shared.log("Playlist", "addTrack failed: \(error.localizedDescription)")
            return false
        }
    }

    // MARK: - Fast Native Stream Resolution (/youtubei/v1/player)

    nonisolated func resolveStreamCandidates(videoId: String) async -> [YTStreamResult] {
        var candidates: [YTStreamResult] = []
        var historyUrl: URL?

        // Candidate #1: ANDROID_VR 1.65.10 (no Cookie to avoid PO-token gating, matching UA only to googlevideo.com)
        let vrContext: [String: Any] = [
            "client": [
                "clientName": "ANDROID_VR",
                "clientVersion": Self.androidVrVersion,
                "deviceMake": "Oculus",
                "deviceModel": "Quest 3",
                "osName": "Android",
                "osVersion": "12L",
                "androidSdkVersion": 32,
                "hl": "en",
                "gl": "IN",
            ]
        ]
        if let vrJson = await fetchPlayerJSON(videoId: videoId, clientName: "ANDROID_VR", context: vrContext, ua: Self.androidVrUserAgent, signedIn: false) {
            let lenSec = Int(((vrJson["videoDetails"] as? [String: Any])?["lengthSeconds"] as? String) ?? "") ?? 0
            if let streaming = vrJson["streamingData"] as? [String: Any],
               let best = pickBestAudioFormat(from: streaming, lengthSeconds: lenSec, userAgent: Self.androidVrUserAgent, clientName: "ANDROID_VR") {
                candidates.append(best)
            }
            if historyUrl == nil,
               let pbStr = (((vrJson["playbackTracking"] as? [String: Any])?["videostatsPlaybackUrl"] as? [String: Any])?["baseUrl"] as? String) {
                historyUrl = URL(string: pbStr)
            }
        }

        // Candidate #2: IOS hlsManifestUrl (plus keep direct IOS audio/mp4 as backup)
        let iosContext: [String: Any] = [
            "client": [
                "clientName": "IOS",
                "clientVersion": Self.iosClientVersion,
                "deviceMake": "Apple",
                "deviceModel": "iPhone16,2",
                "osName": "iPhone",
                "osVersion": "18.3.1.22D72",
                "hl": "en",
                "gl": "IN",
            ]
        ]
        var iosDirectBackup: YTStreamResult?
        if let iosJson = await fetchPlayerJSON(videoId: videoId, clientName: "IOS", context: iosContext, ua: Self.iosUserAgent, signedIn: false) {
            let lenSec = Int(((iosJson["videoDetails"] as? [String: Any])?["lengthSeconds"] as? String) ?? "") ?? 0
            if let streaming = iosJson["streamingData"] as? [String: Any] {
                if let hlsStr = streaming["hlsManifestUrl"] as? String, let hlsUrl = URL(string: hlsStr) {
                    AppDiagnosticsLog.shared.log("Stream", "Queued IOS_HLS for \(videoId) (dur=\(lenSec)s)")
                    candidates.append(YTStreamResult(
                        url: hlsUrl,
                        headers: ["User-Agent": Self.iosUserAgent],
                        durationSeconds: lenSec,
                        clientUsed: "IOS_HLS"
                    ))
                }
                iosDirectBackup = pickBestAudioFormat(from: streaming, lengthSeconds: lenSec, userAgent: Self.iosUserAgent, clientName: "IOS_DIRECT")
            }
            if historyUrl == nil,
               let pbStr = (((iosJson["playbackTracking"] as? [String: Any])?["videostatsPlaybackUrl"] as? [String: Any])?["baseUrl"] as? String) {
                historyUrl = URL(string: pbStr)
            }
        }

        // Candidate #3: TVHTML5_SIMPLY_EMBEDDED_PLAYER (no Cookie)
        let tvContext: [String: Any] = [
            "client": [
                "clientName": "TVHTML5_SIMPLY_EMBEDDED_PLAYER",
                "clientVersion": Self.tvEmbedVersion,
                "hl": "en",
                "gl": "IN",
            ],
            "thirdParty": [
                "embedUrl": "https://www.youtube.com/",
            ],
        ]
        if let tvJson = await fetchPlayerJSON(videoId: videoId, clientName: "TVHTML5_EMBED", context: tvContext, ua: Self.tvEmbedUserAgent, signedIn: false) {
            let lenSec = Int(((tvJson["videoDetails"] as? [String: Any])?["lengthSeconds"] as? String) ?? "") ?? 0
            if let streaming = tvJson["streamingData"] as? [String: Any],
               let tvBest = pickBestAudioFormat(from: streaming, lengthSeconds: lenSec, userAgent: Self.tvEmbedUserAgent, clientName: "TVHTML5_EMBED") {
                candidates.append(tvBest)
            }
        }

        // Append direct IOS mp4 last as final backup if present.
        if let iosDirectBackup {
            candidates.append(iosDirectBackup)
        }

        if let pbUrl = historyUrl {
            Task.detached { [weak self] in
                await self?.pingHistory(url: pbUrl)
            }
        }

        AppDiagnosticsLog.shared.log("Stream", "Total candidates for \(videoId): \(candidates.map(\.clientUsed).joined(separator: ", "))")
        return candidates
    }

    nonisolated private func fetchPlayerJSON(
        videoId: String,
        clientName: String,
        context: [String: Any],
        ua: String,
        signedIn: Bool
    ) async -> [String: Any]? {
        let start = Date()
        do {
            let json = try await postJSON(
                endpoint: "player",
                body: [
                    "context": context,
                    "videoId": videoId,
                    "contentCheckOk": true,
                    "racyCheckOk": true,
                ],
                signedIn: signedIn,
                userAgent: ua
            )
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            AppDiagnosticsLog.shared.log("Stream", "player OK \(clientName) for \(videoId) (\(ms)ms)")
            return json
        } catch {
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            AppDiagnosticsLog.shared.log("Stream", "player ERR \(clientName) for \(videoId) (\(ms)ms): \(error.localizedDescription)")
            return nil
        }
    }

    nonisolated private func pickBestAudioFormat(from streaming: [String: Any], lengthSeconds: Int, userAgent: String, clientName: String) -> YTStreamResult? {
        let adaptive = streaming["adaptiveFormats"] as? [[String: Any]] ?? []
        let muxed = streaming["formats"] as? [[String: Any]] ?? []
        let all = adaptive + muxed

        // Prioritize direct audio/mp4 (itag 141, 140 — hardware AAC decode on iPhone 7 Plus).
        var bestFormat: [String: Any]?
        var bestScore = -1

        for fmt in all {
            guard let urlStr = fmt["url"] as? String, !urlStr.isEmpty else { continue }
            let mime = (fmt["mimeType"] as? String ?? "").lowercased()
            let itag = fmt["itag"] as? Int ?? 0
            let bitrate = fmt["bitrate"] as? Int ?? 0
            let isMp4Audio = mime.hasPrefix("audio/mp4") || itag == 140 || itag == 141
            let isMuxedMp4 = mime.hasPrefix("video/mp4") && (itag == 18 || itag == 22)

            let score: Int
            if itag == 141 { score = 1_000_000 + bitrate }
            else if itag == 140 { score = 900_000 + bitrate }
            else if isMp4Audio { score = 800_000 + bitrate }
            else if isMuxedMp4 { score = 100_000 + bitrate }
            else { continue }

            if score > bestScore {
                bestScore = score
                bestFormat = fmt
            }
        }

        guard let chosen = bestFormat,
              let urlStr = chosen["url"] as? String,
              let url = URL(string: urlStr) else {
            return nil
        }

        let approxMs = Int((chosen["approxDurationMs"] as? String) ?? "") ?? 0
        let duration = lengthSeconds > 0 ? lengthSeconds : (approxMs / 1000)

        // Send ONLY the matching client User-Agent to googlevideo.com (no Cookie, Referer, or Origin).
        let headers = ["User-Agent": userAgent]
        return YTStreamResult(url: url, headers: headers, durationSeconds: duration, clientUsed: clientName)
    }

    nonisolated private func pingHistory(url: URL) async {
        let c = cookie
        guard !c.isEmpty else { return }
        var req = URLRequest(url: url)
        req.setValue(c, forHTTPHeaderField: "Cookie")
        req.setValue(Self.safariUserAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("\(Self.origin)/", forHTTPHeaderField: "Referer")
        _ = try? await session.data(for: req)
    }

    // MARK: - Native LRCLIB Lyrics Client

    nonisolated func fetchLyrics(title: String, artist: String, durationSec: Int) async -> (lines: [KanyonLyricItem], synced: Bool) {
        let primaryArtist = artist.split(separator: ",").first.map { String($0).trimmingCharacters(in: .whitespaces) } ?? artist

        // 1. /api/get
        var getComp = URLComponents(string: "https://lrclib.net/api/get")!
        var qItems = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: primaryArtist),
        ]
        if durationSec > 0 {
            qItems.append(URLQueryItem(name: "duration", value: "\(durationSec)"))
        }
        getComp.queryItems = qItems

        if let url = getComp.url, let parsed = await fetchAndParseLRCLIB(url: url, isArray: false) {
            return parsed
        }

        // 2. Fallback /api/search
        var searchComp = URLComponents(string: "https://lrclib.net/api/search")!
        searchComp.queryItems = [URLQueryItem(name: "q", value: "\(title) \(primaryArtist)")]
        if let url = searchComp.url, let parsed = await fetchAndParseLRCLIB(url: url, isArray: true) {
            return parsed
        }
        return ([], false)
    }

    nonisolated private func fetchAndParseLRCLIB(url: URL, isArray: Bool) async -> ([KanyonLyricItem], Bool)? {
        do {
            var req = URLRequest(url: url)
            req.setValue("KanyonPlay/2.8.0 (iOS)", forHTTPHeaderField: "User-Agent")
            let (data, resp) = try await session.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            let obj: [String: Any]?
            if isArray {
                let arr = try JSONSerialization.jsonObject(with: data) as? [[String: Any]]
                obj = arr?.first(where: { ($0["syncedLyrics"] as? String)?.isEmpty == false }) ?? arr?.first
            } else {
                obj = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            }
            guard let item = obj else { return nil }

            if let synced = item["syncedLyrics"] as? String, !synced.isEmpty {
                let lines = Self.parseLRC(synced)
                if !lines.isEmpty { return (lines, true) }
            }
            if let plain = item["plainLyrics"] as? String, !plain.isEmpty {
                let lines = plain
                    .split(separator: "\n", omittingEmptySubsequences: false)
                    .enumerated()
                    .map { KanyonLyricItem(id: $0.offset, startTimeMs: 0, endTimeMs: 0, text: String($0.element)) }
                    .filter { !$0.text.isEmpty }
                if !lines.isEmpty { return (lines, false) }
            }
        } catch {
            AppDiagnosticsLog.shared.log("Lyrics", "LRCLIB fetch error: \(error.localizedDescription)")
        }
        return nil
    }

    nonisolated private static func parseLRC(_ text: String) -> [KanyonLyricItem] {
        let pattern = #"\[(\d{2}):(\d{2})\.(\d{2,3})\]\s*(.*)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        var result: [KanyonLyricItem] = []
        for rawLine in text.split(separator: "\n") {
            let line = String(rawLine)
            let range = NSRange(line.startIndex..., in: line)
            guard let match = regex.firstMatch(in: line, range: range),
                  let mRange = Range(match.range(at: 1), in: line),
                  let sRange = Range(match.range(at: 2), in: line),
                  let msRange = Range(match.range(at: 3), in: line),
                  let txtRange = Range(match.range(at: 4), in: line) else {
                continue
            }
            let min = Int64(line[mRange]) ?? 0
            let sec = Int64(line[sRange]) ?? 0
            let fracStr = String(line[msRange])
            let ms = Int64(fracStr) ?? 0
            let normalizedMs = fracStr.count == 2 ? ms * 10 : ms
            let startMs = min * 60_000 + sec * 1_000 + normalizedMs
            let words = KanyonLyricItem.stripTags(String(line[txtRange]))
            if !words.isEmpty {
                result.append(KanyonLyricItem(id: result.count, startTimeMs: startMs, endTimeMs: 0, text: words))
            }
        }
        return result
    }

    // MARK: - JSON Traversal & Parsers

    nonisolated private func findDict(in root: Any, key: String) -> [String: Any]? {
        if let dict = root as? [String: Any] {
            if let match = dict[key] as? [String: Any] { return match }
            for value in dict.values {
                if let nested = findDict(in: value, key: key) { return nested }
            }
        } else if let arr = root as? [Any] {
            for item in arr {
                if let nested = findDict(in: item, key: key) { return nested }
            }
        }
        return nil
    }

    nonisolated private static func extractShelfItems(from json: [String: Any]?) -> [[String: Any]] {
        guard let json else { return [] }
        var collected: [[String: Any]] = []
        func walk(_ node: Any) {
            if let dict = node as? [String: Any] {
                if let shelf = dict["musicShelfRenderer"] as? [String: Any],
                   let contents = shelf["contents"] as? [[String: Any]] {
                    collected.append(contentsOf: contents)
                    return
                }
                if let grid = dict["gridRenderer"] as? [String: Any],
                   let items = grid["items"] as? [[String: Any]] {
                    collected.append(contentsOf: items)
                    return
                }
                for v in dict.values { walk(v) }
            } else if let arr = node as? [Any] {
                for v in arr { walk(v) }
            }
        }
        walk(json)
        return collected
    }

    nonisolated private static func parseShelfItem(_ wrap: [String: Any]) -> KanyonTrackItem? {
        if let track = parseListRowTrack(wrap, forceVideo: false) { return track }
        if let track = parseTwoRowTrack(wrap, forceVideo: false) { return track }
        return nil
    }

    nonisolated private static func parseListRowTrack(
        _ wrap: [String: Any],
        forceVideo: Bool,
        fallbackArtist: String = "",
        fallbackArtistId: String = ""
    ) -> KanyonTrackItem? {
        guard let r = wrap["musicResponsiveListItemRenderer"] as? [String: Any] else { return nil }
        let flex = r["flexColumns"] as? [[String: Any]] ?? []
        guard let firstCol = (flex.first?["musicResponsiveListItemFlexColumnRenderer"] as? [String: Any])?["text"] as? [String: Any] else {
            return nil
        }
        let title = extractText(firstCol)
        guard !title.isEmpty else { return nil }

        let runs0 = firstCol["runs"] as? [[String: Any]] ?? []
        let videoId = (r["playlistItemData"] as? [String: Any])?["videoId"] as? String
            ?? (runs0.first?["navigationEndpoint"] as? [String: Any]).flatMap { $0["watchEndpoint"] as? [String: Any] }?["videoId"] as? String
            ?? ""
        guard !videoId.isEmpty else { return nil }

        var artistName = fallbackArtist
        var artistId = fallbackArtistId
        var duration = 0
        var albumName = ""

        if flex.count > 1,
           let secondCol = (flex[1]["musicResponsiveListItemFlexColumnRenderer"] as? [String: Any])?["text"] as? [String: Any],
           let runs = secondCol["runs"] as? [[String: Any]] {
            var artists: [String] = []
            for run in runs {
                let txt = (run["text"] as? String ?? "").trimmingCharacters(in: .whitespaces)
                if txt.isEmpty || txt == "•" || txt == "&" || txt == "," || txt.lowercased() == "song" || txt.lowercased() == "video" { continue }
                if let be = (run["navigationEndpoint"] as? [String: Any])?["browseEndpoint"] as? [String: Any],
                   let bid = be["browseId"] as? String {
                    if bid.hasPrefix("UC") {
                        artists.append(txt)
                        if artistId.isEmpty { artistId = bid }
                    } else if bid.hasPrefix("MPRE") {
                        albumName = txt
                    }
                } else if txt.contains(":") && parseDuration(txt) > 0 {
                    duration = parseDuration(txt)
                } else if artists.isEmpty && !txt.contains("plays") && !txt.contains("views") {
                    artists.append(txt)
                }
            }
            if !artists.isEmpty { artistName = artists.joined(separator: ", ") }
        }

        if let fixed = r["fixedColumns"] as? [[String: Any]],
           let fText = (fixed.first?["musicResponsiveListItemFixedColumnRenderer"] as? [String: Any])?["text"] {
            let d = parseDuration(extractText(fText))
            if d > 0 { duration = d }
        }

        let thumbDict = ((r["thumbnail"] as? [String: Any])?["musicThumbnailRenderer"] as? [String: Any])?["thumbnail"] as? [String: Any]
        let thumb544 = bestThumb(from: thumbDict, size: 544, isVideo: forceVideo)
        let thumb720 = bestThumb(from: thumbDict, size: 720, isVideo: forceVideo)

        return KanyonTrackItem(
            id: videoId,
            title: title,
            artist: artistName,
            artistId: artistId,
            album: albumName,
            thumbnailUrl: thumb544,
            highResThumbnailUrl: thumb720,
            durationSeconds: duration,
            isVideo: forceVideo,
            isLiked: false,
            isExplicit: false,
            browseId: "",
            playlistId: ""
        )
    }

    nonisolated private static func parseTwoRowTrack(
        _ wrap: [String: Any],
        forceVideo: Bool,
        fallbackArtist: String = "",
        fallbackArtistId: String = ""
    ) -> KanyonTrackItem? {
        guard let r = wrap["musicTwoRowItemRenderer"] as? [String: Any] else { return nil }
        let title = extractText(r["title"])
        guard !title.isEmpty else { return nil }
        let subtitle = extractText(r["subtitle"])

        let nav = r["navigationEndpoint"] as? [String: Any]
        let watch = nav?["watchEndpoint"] as? [String: Any]
        let browse = nav?["browseEndpoint"] as? [String: Any]
        let videoId = watch?["videoId"] as? String ?? ""
        let playlistId = watch?["playlistId"] as? String ?? ""
        let browseId = browse?["browseId"] as? String ?? ""

        if videoId.isEmpty && playlistId.isEmpty && browseId.isEmpty { return nil }

        let thumbDict = ((r["thumbnailRenderer"] as? [String: Any])?["musicThumbnailRenderer"] as? [String: Any])?["thumbnail"] as? [String: Any]
        let isVid = forceVideo || (!videoId.isEmpty && browseId.isEmpty && (r["aspectRatio"] as? String)?.contains("RECTANGLE") == true)
        let thumb544 = bestThumb(from: thumbDict, size: 544, isVideo: isVid)
        let thumb720 = bestThumb(from: thumbDict, size: 720, isVideo: isVid)

        return KanyonTrackItem(
            id: videoId,
            title: title,
            artist: subtitle.isEmpty ? fallbackArtist : subtitle,
            artistId: fallbackArtistId,
            album: "",
            thumbnailUrl: thumb544,
            highResThumbnailUrl: thumb720,
            durationSeconds: 0,
            isVideo: isVid,
            isLiked: false,
            isExplicit: false,
            browseId: browseId,
            playlistId: playlistId
        )
    }

    nonisolated private static func parseArtistItem(_ wrap: [String: Any]) -> KanyonArtistItem? {
        guard let r = wrap["musicResponsiveListItemRenderer"] as? [String: Any] else { return nil }
        let browseId = ((r["navigationEndpoint"] as? [String: Any])?["browseEndpoint"] as? [String: Any])?["browseId"] as? String ?? ""
        guard !browseId.isEmpty else { return nil }
        let flex = r["flexColumns"] as? [[String: Any]] ?? []
        let name = (flex.first?["musicResponsiveListItemFlexColumnRenderer"] as? [String: Any]).map { extractText($0["text"]) } ?? ""
        guard !name.isEmpty else { return nil }
        let thumbDict = ((r["thumbnail"] as? [String: Any])?["musicThumbnailRenderer"] as? [String: Any])?["thumbnail"] as? [String: Any]
        return KanyonArtistItem(
            id: browseId,
            name: name,
            thumbnailUrl: bestThumb(from: thumbDict, size: 544),
            subscribers: "",
            isSubscribed: false
        )
    }

    nonisolated private static func parseTwoRowArtist(_ wrap: [String: Any]) -> KanyonArtistItem? {
        guard let r = wrap["musicTwoRowItemRenderer"] as? [String: Any] else { return nil }
        let browseId = ((r["navigationEndpoint"] as? [String: Any])?["browseEndpoint"] as? [String: Any])?["browseId"] as? String ?? ""
        guard !browseId.isEmpty else { return nil }
        let name = extractText(r["title"])
        let subs = extractText(r["subtitle"])
        let thumbDict = ((r["thumbnailRenderer"] as? [String: Any])?["musicThumbnailRenderer"] as? [String: Any])?["thumbnail"] as? [String: Any]
        return KanyonArtistItem(
            id: browseId,
            name: name,
            thumbnailUrl: bestThumb(from: thumbDict, size: 544),
            subscribers: subs,
            isSubscribed: false
        )
    }

    nonisolated private static func parsePlaylistItem(_ wrap: [String: Any], isAlbum: Bool) -> KanyonPlaylistItem? {
        guard let r = wrap["musicResponsiveListItemRenderer"] as? [String: Any] else { return nil }
        let browseId = ((r["navigationEndpoint"] as? [String: Any])?["browseEndpoint"] as? [String: Any])?["browseId"] as? String ?? ""
        guard !browseId.isEmpty else { return nil }
        let flex = r["flexColumns"] as? [[String: Any]] ?? []
        let title = (flex.first?["musicResponsiveListItemFlexColumnRenderer"] as? [String: Any]).map { extractText($0["text"]) } ?? ""
        let author = (flex.count > 1 ? (flex[1]["musicResponsiveListItemFlexColumnRenderer"] as? [String: Any]).map { extractText($0["text"]) } : nil) ?? ""
        let thumbDict = ((r["thumbnail"] as? [String: Any])?["musicThumbnailRenderer"] as? [String: Any])?["thumbnail"] as? [String: Any]
        return KanyonPlaylistItem(
            id: browseId,
            title: title,
            author: author,
            thumbnailUrl: bestThumb(from: thumbDict, size: 544),
            itemCount: "",
            isAlbum: isAlbum
        )
    }

    nonisolated private static func parseTwoRowPlaylist(_ wrap: [String: Any], isAlbum: Bool, fallbackAuthor: String) -> KanyonPlaylistItem? {
        guard let r = wrap["musicTwoRowItemRenderer"] as? [String: Any] else { return nil }
        let browseId = ((r["navigationEndpoint"] as? [String: Any])?["browseEndpoint"] as? [String: Any])?["browseId"] as? String ?? ""
        guard !browseId.isEmpty else { return nil }
        let title = extractText(r["title"])
        let subtitle = extractText(r["subtitle"])
        let thumbDict = ((r["thumbnailRenderer"] as? [String: Any])?["musicThumbnailRenderer"] as? [String: Any])?["thumbnail"] as? [String: Any]
        return KanyonPlaylistItem(
            id: browseId,
            title: title,
            author: subtitle.isEmpty ? fallbackAuthor : subtitle,
            thumbnailUrl: bestThumb(from: thumbDict, size: 544),
            itemCount: "",
            isAlbum: isAlbum
        )
    }
}

private extension String {
    nonisolated func ifEmpty(_ fallback: String) -> String {
        isEmpty ? fallback : self
    }
}
