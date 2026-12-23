@file:OptIn(kotlinx.cinterop.ExperimentalForeignApi::class)

package com.kanyonsix.play.core

import com.maxrave.common.AppIdentity
import com.maxrave.common.Config.SERVICE_SCOPE
import com.maxrave.data.di.loader.loadAllModules
import com.maxrave.data.io.fileDir
import com.maxrave.domain.data.entities.ArtistEntity
import com.maxrave.domain.data.entities.SongEntity
import com.maxrave.domain.data.model.home.HomeItem
import com.maxrave.domain.data.model.metadata.Lyrics
import com.maxrave.domain.data.model.searchResult.songs.Thumbnail
import com.maxrave.domain.manager.DataStoreManager
import com.maxrave.domain.repository.AccountRepository
import com.maxrave.domain.repository.ArtistRepository
import com.maxrave.domain.repository.HomeRepository
import com.maxrave.domain.repository.LyricsCanvasRepository
import com.maxrave.domain.repository.PlaylistRepository
import com.maxrave.domain.repository.SearchRepository
import com.maxrave.domain.repository.SongRepository
import com.maxrave.domain.repository.StreamRepository
import com.maxrave.domain.utils.Resource
import com.maxrave.kotlinytmusicscraper.YouTube
import com.maxrave.logger.Logger
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.IO
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.firstOrNull
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.koin.core.component.KoinComponent
import org.koin.core.component.inject
import org.koin.core.context.startKoin
import org.koin.core.qualifier.named
import platform.Foundation.NSString
import platform.Foundation.NSUTF8StringEncoding
import platform.Foundation.stringWithContentsOfFile

/** Swift-friendly immutable track/card model shared across Home, Search, Library, and Now Playing. */
data class KanyonTrack(
    val videoId: String,
    val title: String,
    val artist: String,
    val artistId: String,
    val album: String,
    val thumbnailUrl: String,
    val highResThumbnailUrl: String,
    val durationSeconds: Int,
    val isVideo: Boolean,
    val isLiked: Boolean,
    val isExplicit: Boolean,
    val browseId: String,
    val playlistId: String,
)

/** Swift-friendly Home shelf containing a section header and its tracks/cards. */
data class KanyonSection(
    val title: String,
    val tracks: List<KanyonTrack>,
)

/** Swift-friendly paginated Home response with optional continuation token. */
data class KanyonHomePage(
    val sections: List<KanyonSection>,
    val continuation: String?,
)

/** Swift-friendly Artist card used in Search, Library, and Artist Page. */
data class KanyonArtist(
    val channelId: String,
    val name: String,
    val thumbnailUrl: String,
    val subscribers: String,
    val isSubscribed: Boolean,
)

/** Swift-friendly Playlist / Album card. */
data class KanyonPlaylist(
    val browseId: String,
    val title: String,
    val author: String,
    val thumbnailUrl: String,
    val itemCount: String,
    val isAlbum: Boolean,
)

/** Swift-friendly YouTube Music mood/genre chip. */
data class KanyonMoodItem(
    val title: String,
    val params: String,
    val stripeColor: Long,
)

/** Swift-friendly account profile. */
data class KanyonAccount(
    val name: String,
    val email: String,
    val avatarUrl: String,
)

/** Swift-friendly full artist profile for About the Artist card and Artist Page. */
data class KanyonArtistPage(
    val channelId: String,
    val name: String,
    val bannerUrl: String,
    val subscribers: String,
    val description: String,
    val isSubscribed: Boolean,
    val topSongs: List<KanyonTrack>,
    val albums: List<KanyonPlaylist>,
    val videos: List<KanyonTrack>,
    val relatedArtists: List<KanyonArtist>,
)

/** Swift-friendly combined Search response. */
data class KanyonSearchResult(
    val artists: List<KanyonArtist>,
    val songs: List<KanyonTrack>,
    val videos: List<KanyonTrack>,
    val albums: List<KanyonPlaylist>,
    val playlists: List<KanyonPlaylist>,
)

/** Swift-friendly lyric line (timed or plain, enhanced-LRC tags stripped). */
data class KanyonLyricLine(
    val startTimeMs: Long,
    val endTimeMs: Long,
    val text: String,
)

/**
 * Lightweight facade over Kanyon Play's shared `core/` modules for the native SwiftUI iOS app.
 *
 * Uses YouTube Music directly + LRCLIB as the sole lyrics provider (zero Spotify code).
 */
object KanyonCore : KoinComponent {
    private const val TAG = "KanyonCore"
    private const val VERSION_NAME = "2.8.0"
    private val enhancedLrcTagRegex = Regex("<\\d{2}:\\d{2}\\.\\d{2,3}>")

    private val facadeScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private var initialized = false

    private val dataStoreManager: DataStoreManager by inject()
    private val accountRepository: AccountRepository by inject()
    private val artistRepository: ArtistRepository by inject()
    private val homeRepository: HomeRepository by inject()
    private val playlistRepository: PlaylistRepository by inject()
    private val searchRepository: SearchRepository by inject()
    private val songRepository: SongRepository by inject()
    private val streamRepository: StreamRepository by inject()
    private val lyricsCanvasRepository: LyricsCanvasRepository by inject()
    private val youTube: YouTube by inject()

    fun initialize() {
        if (initialized) return
        initialized = true
        runCatching {
            Logger.enableFileLogging("${fileDir()}/logs")
            val identity = AppIdentity(
                applicationId = "com.kanyonsix.play",
                versionName = VERSION_NAME,
                platform = "iOS",
                isDevBuild = false,
            )
            startKoin { }
            loadAllModules(identity)
            getKoin().get<CoroutineScope>(named(SERVICE_SCOPE))
            Logger.i(TAG, "KanyonCore initialized")
        }.onFailure { err ->
            initialized = false
            Logger.e(TAG, "Failed to initialize KanyonCore", err)
        }
    }

    // MARK: - Auth & Account

    fun isYouTubeLoggedIn(completion: (Boolean) -> Unit) {
        ensureInitialized()
        facadeScope.launch {
            val logged = runCatching {
                dataStoreManager.loggedIn.first() == DataStoreManager.TRUE &&
                    dataStoreManager.cookie.first().isNotBlank()
            }.getOrDefault(false)
            withContext(Dispatchers.Main) { completion(logged) }
        }
    }

    fun saveYouTubeCookie(cookie: String, completion: (Boolean) -> Unit) {
        ensureInitialized()
        facadeScope.launch {
            val ok = runCatching {
                val cleaned = cookie.trim()
                dataStoreManager.setCookie(cleaned, pageId = null, authUser = 0)
                dataStoreManager.setLoggedIn(true)
                youTube.cookie = cleaned
                true
            }.getOrDefault(false)
            withContext(Dispatchers.Main) { completion(ok) }
        }
    }

    fun logoutYouTube(completion: () -> Unit) {
        ensureInitialized()
        facadeScope.launch {
            runCatching {
                dataStoreManager.setCookie("", pageId = null, authUser = 0)
                dataStoreManager.setLoggedIn(false)
                youTube.cookie = null
            }
            withContext(Dispatchers.Main) { completion() }
        }
    }

    fun fetchAccountProfile(completion: (KanyonAccount?) -> Unit) {
        ensureInitialized()
        facadeScope.launch {
            val account = runCatching {
                val cookie = dataStoreManager.cookie.first()
                if (cookie.isBlank()) return@runCatching null
                val info = accountRepository.getAccountInfo(cookie).firstOrNull()?.firstOrNull()
                    ?: return@runCatching null
                KanyonAccount(
                    name = info.name,
                    email = info.email,
                    avatarUrl = rewriteSquareUrl(info.thumbnails.lastOrNull()?.url.orEmpty(), 544),
                )
            }.onFailure { err ->
                Logger.e(TAG, "fetchAccountProfile failed", err)
            }.getOrNull()
            withContext(Dispatchers.Main) { completion(account) }
        }
    }

    // MARK: - Home & Moods (with infinite-scroll continuation)

    fun fetchHome(params: String? = null, completion: (KanyonHomePage, String?) -> Unit) {
        ensureInitialized()
        facadeScope.launch {
            runCatching {
                val res = homeRepository.getHomeData(
                    params = params,
                    viewString = "views",
                    songString = "Song",
                ).firstOrNull()
                when (res) {
                    is Resource.Success -> {
                        val cont = res.data?.first
                        val sections = res.data?.second.orEmpty().mapNotNull { it.toKanyonSection() }
                        KanyonHomePage(sections = sections, continuation = cont)
                    }
                    is Resource.Error -> throw IllegalStateException(res.message ?: "Failed to load home feed")
                    null -> KanyonHomePage(emptyList(), null)
                }
            }.onSuccess { page ->
                withContext(Dispatchers.Main) { completion(page, null) }
            }.onFailure { err ->
                Logger.e(TAG, "fetchHome failed", err)
                withContext(Dispatchers.Main) { completion(KanyonHomePage(emptyList(), null), err.message ?: "Network error") }
            }
        }
    }

    fun fetchHomeContinue(continuation: String, completion: (KanyonHomePage, String?) -> Unit) {
        ensureInitialized()
        if (continuation.isBlank()) {
            completion(KanyonHomePage(emptyList(), null), null)
            return
        }
        facadeScope.launch {
            runCatching {
                val res = homeRepository.getHomeDataContinue(
                    continueParam = continuation,
                    viewString = "views",
                    songString = "Song",
                ).firstOrNull()
                when (res) {
                    is Resource.Success -> {
                        val next = res.data?.first
                        val sections = res.data?.second.orEmpty().mapNotNull { it.toKanyonSection() }
                        KanyonHomePage(sections = sections, continuation = next)
                    }
                    is Resource.Error -> throw IllegalStateException(res.message ?: "Failed to load more")
                    null -> KanyonHomePage(emptyList(), null)
                }
            }.onSuccess { page ->
                withContext(Dispatchers.Main) { completion(page, null) }
            }.onFailure { err ->
                Logger.e(TAG, "fetchHomeContinue failed", err)
                withContext(Dispatchers.Main) { completion(KanyonHomePage(emptyList(), null), err.message) }
            }
        }
    }

    fun fetchMoods(completion: (List<KanyonMoodItem>) -> Unit) {
        ensureInitialized()
        facadeScope.launch {
            val moods = runCatching {
                val res = homeRepository.getMoodAndMomentsData().firstOrNull()
                val sections = (res as? Resource.Success)?.data?.sections.orEmpty()
                sections.flatMap { section ->
                    section.items.map { item ->
                        KanyonMoodItem(
                            title = item.title,
                            params = item.params,
                            stripeColor = item.stripeColor,
                        )
                    }
                }
            }.getOrElse { emptyList() }
            withContext(Dispatchers.Main) { completion(moods) }
        }
    }

    // MARK: - Parallel Search

    fun search(query: String, completion: (KanyonSearchResult, String?) -> Unit) {
        ensureInitialized()
        val trimmed = query.trim()
        if (trimmed.isEmpty()) {
            completion(KanyonSearchResult(emptyList(), emptyList(), emptyList(), emptyList(), emptyList()), null)
            return
        }
        facadeScope.launch {
            runCatching {
                coroutineScope {
                    val artistsDef = async { runCatching { searchRepository.getSearchDataArtist(trimmed).firstOrNull() }.getOrNull() }
                    val songsDef = async { runCatching { searchRepository.getSearchDataSong(trimmed).firstOrNull() }.getOrNull() }
                    val videosDef = async { runCatching { searchRepository.getSearchDataVideo(trimmed).firstOrNull() }.getOrNull() }
                    val albumsDef = async { runCatching { searchRepository.getSearchDataAlbum(trimmed).firstOrNull() }.getOrNull() }
                    val playlistsDef = async { runCatching { searchRepository.getSearchDataPlaylist(trimmed).firstOrNull() }.getOrNull() }

                    val artistsRes = artistsDef.await()
                    val songsRes = songsDef.await()
                    val videosRes = videosDef.await()
                    val albumsRes = albumsDef.await()
                    val playlistsRes = playlistsDef.await()

                    val artists = (artistsRes as? Resource.Success)?.data.orEmpty().map { a ->
                        KanyonArtist(
                            channelId = a.browseId,
                            name = a.artist,
                            thumbnailUrl = pickSquareThumbnail(a.thumbnails, 544),
                            subscribers = "",
                            isSubscribed = false,
                        )
                    }

                    val songs = (songsRes as? Resource.Success)?.data.orEmpty().map { song ->
                        KanyonTrack(
                            videoId = song.videoId,
                            title = song.title.orEmpty(),
                            artist = song.artists.orEmpty().joinToString(", ") { it.name },
                            artistId = song.artists?.firstOrNull()?.id.orEmpty(),
                            album = song.album?.name.orEmpty(),
                            thumbnailUrl = pickSquareThumbnail(song.thumbnails, 544),
                            highResThumbnailUrl = pickSquareThumbnail(song.thumbnails, 720),
                            durationSeconds = song.durationSeconds ?: 0,
                            isVideo = false,
                            isLiked = false,
                            isExplicit = song.isExplicit == true,
                            browseId = song.album?.id.orEmpty(),
                            playlistId = "",
                        )
                    }

                    val videos = (videosRes as? Resource.Success)?.data.orEmpty().map { video ->
                        val orig = video.thumbnails?.lastOrNull()?.url.orEmpty()
                        KanyonTrack(
                            videoId = video.videoId,
                            title = video.title,
                            artist = video.artists.orEmpty().joinToString(", ") { it.name },
                            artistId = video.artists?.firstOrNull()?.id.orEmpty(),
                            album = "",
                            thumbnailUrl = orig,
                            highResThumbnailUrl = orig,
                            durationSeconds = video.durationSeconds ?: 0,
                            isVideo = true,
                            isLiked = false,
                            isExplicit = false,
                            browseId = "",
                            playlistId = "",
                        )
                    }

                    val albums = (albumsRes as? Resource.Success)?.data.orEmpty().map { album ->
                        KanyonPlaylist(
                            browseId = album.browseId,
                            title = album.title,
                            author = album.artists.joinToString(", ") { it.name },
                            thumbnailUrl = pickSquareThumbnail(album.thumbnails, 544),
                            itemCount = album.year,
                            isAlbum = true,
                        )
                    }

                    val playlists = (playlistsRes as? Resource.Success)?.data.orEmpty().map { pl ->
                        KanyonPlaylist(
                            browseId = pl.browseId,
                            title = pl.title,
                            author = pl.author,
                            thumbnailUrl = pickSquareThumbnail(pl.thumbnails, 544),
                            itemCount = pl.itemCount,
                            isAlbum = false,
                        )
                    }

                    KanyonSearchResult(artists, songs, videos, albums, playlists)
                }
            }.onSuccess { result ->
                withContext(Dispatchers.Main) { completion(result, null) }
            }.onFailure { err ->
                Logger.e(TAG, "search failed", err)
                withContext(Dispatchers.Main) {
                    completion(
                        KanyonSearchResult(emptyList(), emptyList(), emptyList(), emptyList(), emptyList()),
                        err.message ?: "Search failed",
                    )
                }
            }
        }
    }

    // MARK: - Library, Playlists & Artists

    fun fetchLikedSongs(completion: (List<KanyonTrack>) -> Unit) {
        ensureInitialized()
        facadeScope.launch {
            val tracks = runCatching {
                songRepository.getLikedSongs().first().map { entity ->
                    val rawThumb = entity.thumbnails.orEmpty()
                    val isVid = entity.videoType.contains("OMV", ignoreCase = true)
                    KanyonTrack(
                        videoId = entity.videoId,
                        title = entity.title,
                        artist = entity.artistName.orEmpty().joinToString(", "),
                        artistId = entity.artistId?.firstOrNull().orEmpty(),
                        album = entity.albumName.orEmpty(),
                        thumbnailUrl = if (isVid) rawThumb else rewriteSquareUrl(rawThumb, 544),
                        highResThumbnailUrl = if (isVid) rawThumb else rewriteSquareUrl(rawThumb, 720),
                        durationSeconds = entity.durationSeconds,
                        isVideo = isVid,
                        isLiked = true,
                        isExplicit = entity.isExplicit,
                        browseId = entity.albumId.orEmpty(),
                        playlistId = "",
                    )
                }
            }.getOrElse { err ->
                Logger.e(TAG, "fetchLikedSongs failed", err)
                emptyList()
            }
            withContext(Dispatchers.Main) { completion(tracks) }
        }
    }

    fun fetchUserPlaylists(completion: (List<KanyonPlaylist>) -> Unit) {
        ensureInitialized()
        facadeScope.launch {
            val playlists = runCatching {
                playlistRepository.getLibraryPlaylist().firstOrNull().orEmpty().map { pl ->
                    KanyonPlaylist(
                        browseId = pl.browseId,
                        title = pl.title,
                        author = pl.author,
                        thumbnailUrl = pickSquareThumbnail(pl.thumbnails, 544),
                        itemCount = pl.itemCount,
                        isAlbum = false,
                    )
                }
            }.getOrElse { err ->
                Logger.e(TAG, "fetchUserPlaylists failed", err)
                emptyList()
            }
            withContext(Dispatchers.Main) { completion(playlists) }
        }
    }

    fun fetchFollowedArtists(completion: (List<KanyonArtist>) -> Unit) {
        ensureInitialized()
        facadeScope.launch {
            val artists = runCatching {
                artistRepository.getFollowedArtists().first().map { a ->
                    KanyonArtist(
                        channelId = a.channelId,
                        name = a.name,
                        thumbnailUrl = rewriteSquareUrl(a.thumbnails.orEmpty(), 544),
                        subscribers = "",
                        isSubscribed = true,
                    )
                }
            }.getOrElse { emptyList() }
            withContext(Dispatchers.Main) { completion(artists) }
        }
    }

    fun fetchPlaylistTracks(playlistId: String, completion: (List<KanyonTrack>, String?) -> Unit) {
        ensureInitialized()
        facadeScope.launch {
            runCatching {
                val res = playlistRepository.getFullPlaylistData(playlistId, viewString = "views").firstOrNull()
                when (res) {
                    is Resource.Success -> res.data?.tracks.orEmpty().map { t ->
                        val isVid = t.videoType?.contains("OMV", ignoreCase = true) == true
                        KanyonTrack(
                            videoId = t.videoId,
                            title = t.title,
                            artist = t.artists.orEmpty().joinToString(", ") { it.name },
                            artistId = t.artists?.firstOrNull()?.id.orEmpty(),
                            album = t.album?.name.orEmpty(),
                            thumbnailUrl = if (isVid) t.thumbnails?.lastOrNull()?.url.orEmpty() else pickSquareThumbnail(t.thumbnails, 544),
                            highResThumbnailUrl = if (isVid) t.thumbnails?.lastOrNull()?.url.orEmpty() else pickSquareThumbnail(t.thumbnails, 720),
                            durationSeconds = t.durationSeconds ?: 0,
                            isVideo = isVid,
                            isLiked = t.likeStatus == "LIKE",
                            isExplicit = t.isExplicit,
                            browseId = t.album?.id.orEmpty(),
                            playlistId = playlistId,
                        )
                    }
                    is Resource.Error -> throw IllegalStateException(res.message ?: "Failed to load playlist")
                    null -> emptyList()
                }
            }.onSuccess { tracks ->
                withContext(Dispatchers.Main) { completion(tracks, null) }
            }.onFailure { err ->
                Logger.e(TAG, "fetchPlaylistTracks failed", err)
                withContext(Dispatchers.Main) { completion(emptyList(), err.message) }
            }
        }
    }

    fun createYouTubePlaylist(title: String, completion: (String?, String?) -> Unit) {
        ensureInitialized()
        facadeScope.launch {
            val result = runCatching {
                youTube.createPlaylist(title.trim(), null).getOrThrow().playlistId
            }
            withContext(Dispatchers.Main) {
                result
                    .onSuccess { id -> completion(id, null) }
                    .onFailure { err ->
                        Logger.e(TAG, "createYouTubePlaylist failed", err)
                        completion(null, err.message ?: "Failed to create playlist")
                    }
            }
        }
    }

    fun addTrackToYouTubePlaylist(playlistId: String, videoId: String, completion: (Boolean) -> Unit) {
        ensureInitialized()
        facadeScope.launch {
            val ok = youTube.addPlaylistItem(playlistId, videoId).isSuccess
            withContext(Dispatchers.Main) { completion(ok) }
        }
    }

    fun toggleSubscribeArtist(channelId: String, name: String, thumbnailUrl: String, subscribed: Boolean, completion: (Boolean) -> Unit) {
        ensureInitialized()
        facadeScope.launch {
            val ok = runCatching {
                if (channelId.isBlank()) return@runCatching false
                val existing = artistRepository.getArtistById(channelId).firstOrNull()
                if (existing == null) {
                    artistRepository.insertArtist(
                        ArtistEntity(
                            channelId = channelId,
                            name = name,
                            thumbnails = thumbnailUrl.ifEmpty { null },
                            followed = subscribed,
                        ),
                    )
                } else {
                    artistRepository.updateFollowedStatus(channelId, if (subscribed) 1 else 0)
                }
                if (subscribed) {
                    youTube.subscribeChannel(channelId)
                } else {
                    youTube.unsubscribeChannel(channelId)
                }
                true
            }.getOrElse { err ->
                Logger.e(TAG, "toggleSubscribeArtist failed", err)
                false
            }
            withContext(Dispatchers.Main) { completion(ok) }
        }
    }

    fun fetchArtistPage(channelId: String, completion: (KanyonArtistPage?) -> Unit) {
        ensureInitialized()
        if (channelId.isBlank()) {
            completion(null)
            return
        }
        facadeScope.launch {
            val page = runCatching {
                val res = artistRepository.getArtistData(channelId).firstOrNull()
                val browse = (res as? Resource.Success)?.data ?: return@runCatching null
                val banner = pickSquareThumbnail(browse.thumbnails, 1080)
                val topSongs = browse.songs?.results.orEmpty().map { s ->
                    val isVid = s.videoType?.contains("OMV", ignoreCase = true) == true
                    KanyonTrack(
                        videoId = s.videoId,
                        title = s.title,
                        artist = s.artists.orEmpty().joinToString(", ") { it.name }.ifEmpty { browse.name },
                        artistId = channelId,
                        album = s.album.name,
                        thumbnailUrl = if (isVid) s.thumbnails.lastOrNull()?.url.orEmpty() else pickSquareThumbnail(s.thumbnails, 544),
                        highResThumbnailUrl = if (isVid) s.thumbnails.lastOrNull()?.url.orEmpty() else pickSquareThumbnail(s.thumbnails, 720),
                        durationSeconds = s.durationSeconds,
                        isVideo = isVid,
                        isLiked = s.likeStatus == "LIKE",
                        isExplicit = s.isExplicit,
                        browseId = s.album.id.orEmpty(),
                        playlistId = "",
                    )
                }
                val albums = browse.albums?.results.orEmpty().map { a ->
                    KanyonPlaylist(
                        browseId = a.browseId,
                        title = a.title,
                        author = browse.name,
                        thumbnailUrl = pickSquareThumbnail(a.thumbnails, 544),
                        itemCount = a.year.orEmpty(),
                        isAlbum = true,
                    )
                }
                val videos = browse.video.orEmpty().map { v ->
                    val orig = v.thumbnails?.lastOrNull()?.url.orEmpty()
                    KanyonTrack(
                        videoId = v.videoId,
                        title = v.title,
                        artist = v.artists.orEmpty().joinToString(", ") { it.name }.ifEmpty { browse.name },
                        artistId = channelId,
                        album = "",
                        thumbnailUrl = orig,
                        highResThumbnailUrl = orig,
                        durationSeconds = v.durationSeconds ?: 0,
                        isVideo = true,
                        isLiked = false,
                        isExplicit = false,
                        browseId = "",
                        playlistId = "",
                    )
                }
                val relatedArtists = browse.related?.results.orEmpty().map { r ->
                    KanyonArtist(
                        channelId = r.browseId,
                        name = r.title,
                        thumbnailUrl = pickSquareThumbnail(r.thumbnails, 544),
                        subscribers = r.subscribers,
                        isSubscribed = false,
                    )
                }
                KanyonArtistPage(
                    channelId = browse.channelId ?: channelId,
                    name = browse.name,
                    bannerUrl = banner,
                    subscribers = browse.subscribers.orEmpty(),
                    description = browse.description.orEmpty(),
                    isSubscribed = browse.subscribed == true,
                    topSongs = topSongs,
                    albums = albums,
                    videos = videos,
                    relatedArtists = relatedArtists,
                )
            }.onFailure { err ->
                Logger.e(TAG, "fetchArtistPage failed for $channelId", err)
            }.getOrNull()
            withContext(Dispatchers.Main) { completion(page) }
        }
    }

    // MARK: - Playback, History & Like Sync

    fun toggleLike(track: KanyonTrack, liked: Boolean, completion: (Boolean) -> Unit) {
        ensureInitialized()
        facadeScope.launch {
            val ok = runCatching {
                val existing = songRepository.getSongById(track.videoId).firstOrNull()
                if (existing == null) {
                    songRepository.insertSong(
                        SongEntity(
                            videoId = track.videoId,
                            albumName = track.album.ifEmpty { null },
                            artistId = track.artistId.takeIf { it.isNotBlank() }?.let { listOf(it) },
                            artistName = track.artist.split(", ").filter { it.isNotBlank() },
                            duration = formatSeconds(track.durationSeconds),
                            durationSeconds = track.durationSeconds,
                            isAvailable = true,
                            isExplicit = track.isExplicit,
                            likeStatus = if (liked) "LIKE" else "INDIFFERENT",
                            thumbnails = track.thumbnailUrl.ifEmpty { null },
                            title = track.title,
                            videoType = if (track.isVideo) "MUSIC_VIDEO_TYPE_OMV" else "MUSIC_VIDEO_TYPE_ATV",
                            category = null,
                            resultType = null,
                            liked = liked,
                        ),
                    ).firstOrNull()
                }
                songRepository.updateLikeStatus(track.videoId, if (liked) 1 else 0)
                if (liked) {
                    songRepository.addToYouTubeLiked(track.videoId).firstOrNull()
                } else {
                    songRepository.removeFromYouTubeLiked(track.videoId).firstOrNull()
                }
                true
            }.getOrElse { err ->
                Logger.e(TAG, "toggleLike failed", err)
                false
            }
            withContext(Dispatchers.Main) { completion(ok) }
        }
    }

    fun resolveStreamUrl(videoId: String, completion: (String?, Int, String?) -> Unit) {
        ensureInitialized()
        facadeScope.launch {
            runCatching {
                val url = streamRepository.getStream(
                    dataStoreManager = dataStoreManager,
                    videoId = videoId,
                    isDownloading = false,
                    isVideo = false,
                    muxed = false,
                    audioMimeType = "audio/mp4",
                ).firstOrNull()
                val fmt = streamRepository.getNewFormat(videoId).firstOrNull()
                Pair(url, fmt?.lengthSeconds ?: 0)
            }.onSuccess { (url, lengthSeconds) ->
                withContext(Dispatchers.Main) {
                    if (url.isNullOrBlank()) {
                        completion(null, 0, "No playable audio stream found")
                    } else {
                        completion(url, lengthSeconds, null)
                    }
                }
                if (!url.isNullOrBlank()) {
                    reportPlaybackHistory(videoId)
                }
            }.onFailure { err ->
                Logger.e(TAG, "resolveStreamUrl failed for $videoId", err)
                withContext(Dispatchers.Main) { completion(null, 0, err.message ?: "Stream error") }
            }
        }
    }

    private fun reportPlaybackHistory(videoId: String) {
        facadeScope.launch {
            runCatching {
                val fmt = streamRepository.getNewFormat(videoId).firstOrNull() ?: return@runCatching
                val playback = fmt.playbackTrackingVideostatsPlaybackUrl ?: return@runCatching
                val atr = fmt.playbackTrackingAtrUrl ?: return@runCatching
                val watchTime = fmt.playbackTrackingVideostatsWatchtimeUrl ?: return@runCatching
                val cpn = fmt.cpn ?: return@runCatching
                streamRepository.initPlayback(playback, atr, watchTime, cpn, null).firstOrNull()
            }.onFailure { err ->
                Logger.w(TAG, "reportPlaybackHistory skipped: ${err.message}")
            }
        }
    }

    // MARK: - LRCLIB Lyrics Only

    fun fetchLyrics(
        videoId: String,
        title: String,
        artist: String,
        durationSeconds: Int,
        completion: (List<KanyonLyricLine>, Boolean) -> Unit,
    ) {
        ensureInitialized()
        facadeScope.launch {
            val lyrics: Lyrics? = runCatching {
                val lrc = lyricsCanvasRepository.getLrclibLyricsData(
                    sartist = artist,
                    strack = title,
                    duration = durationSeconds.takeIf { it > 0 },
                ).firstOrNull()
                (lrc as? Resource.Success)?.data
            }.onFailure { err ->
                Logger.e(TAG, "fetchLyrics failed for $videoId", err)
            }.getOrNull()

            val lines = lyrics?.lines.orEmpty().map { line ->
                val cleaned = enhancedLrcTagRegex.replace(line.words, "").replace(Regex("\\s+"), " ").trim()
                KanyonLyricLine(
                    startTimeMs = line.startTimeMs.toLongOrNull() ?: 0L,
                    endTimeMs = line.endTimeMs.toLongOrNull() ?: 0L,
                    text = cleaned,
                )
            }
            val isSynced = lyrics?.syncType?.contains("LINE", ignoreCase = true) == true
            withContext(Dispatchers.Main) { completion(lines, isSynced) }
        }
    }

    // MARK: - Diagnostics

    fun getLogText(): String {
        val header = "Kanyon Play $VERSION_NAME · iOS\n"
        val files = Logger.logFiles(Logger.ERROR_LOG)
        val body = buildString {
            for (path in files) {
                val text = NSString.stringWithContentsOfFile(path, encoding = NSUTF8StringEncoding, error = null)
                if (!text.isNullOrEmpty()) {
                    append(text)
                    append("\n")
                }
            }
        }
        return if (body.isBlank()) "${header}\nNo errors recorded." else "$header\n$body"
    }

    private fun ensureInitialized() {
        if (!initialized) initialize()
    }

    private fun HomeItem.toKanyonSection(): KanyonSection? {
        val tracks = contents.mapNotNull { item ->
            val card = item ?: return@mapNotNull null
            val vid = card.videoId.orEmpty()
            val bid = card.browseId.orEmpty()
            val pid = card.playlistId.orEmpty()
            // Preserve album, playlist, and artist shelf cards too (not only videoId items).
            if (vid.isBlank() && bid.isBlank() && pid.isBlank()) return@mapNotNull null
            val isVid = card.videoType?.contains("OMV", ignoreCase = true) == true
            KanyonTrack(
                videoId = vid,
                title = card.title,
                artist = card.artists.orEmpty().joinToString(", ") { it.name },
                artistId = card.artists?.firstOrNull()?.id.orEmpty(),
                album = card.album?.name.orEmpty(),
                thumbnailUrl = if (isVid) card.thumbnails.lastOrNull()?.url.orEmpty() else pickSquareThumbnail(card.thumbnails, 544),
                highResThumbnailUrl = if (isVid) card.thumbnails.lastOrNull()?.url.orEmpty() else pickSquareThumbnail(card.thumbnails, 720),
                durationSeconds = card.durationSeconds ?: 0,
                isVideo = isVid,
                isLiked = false,
                isExplicit = card.isExplicit == true,
                browseId = bid,
                playlistId = pid,
            )
        }
        if (tracks.isEmpty()) return null
        return KanyonSection(title = title, tracks = tracks)
    }

    private fun pickSquareThumbnail(thumbnails: List<Thumbnail>?, size: Int): String {
        val url = thumbnails?.lastOrNull()?.url.orEmpty()
        return rewriteSquareUrl(url, size)
    }

    private fun rewriteSquareUrl(url: String, size: Int): String {
        if (url.isBlank()) return url
        return if (url.contains("lh3.googleusercontent.com") || url.contains("yt3.ggpht.com")) {
            url.replace(Regex("=w\\d+-h\\d+[^?&#]*"), "=w$size-h$size-l90-rj")
        } else {
            url
        }
    }

    private fun formatSeconds(seconds: Int): String {
        if (seconds <= 0) return "0:00"
        val m = seconds / 60
        val s = seconds % 60
        return "$m:${s.toString().padStart(2, '0')}"
    }
}
