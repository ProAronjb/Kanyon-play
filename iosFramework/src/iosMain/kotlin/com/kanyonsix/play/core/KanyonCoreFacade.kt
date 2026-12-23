@file:OptIn(kotlinx.cinterop.ExperimentalForeignApi::class)

package com.kanyonsix.play.core

import com.maxrave.common.AppIdentity
import com.maxrave.common.Config.SERVICE_SCOPE
import com.maxrave.data.di.loader.loadAllModules
import com.maxrave.data.io.fileDir
import com.maxrave.domain.data.entities.SongEntity
import com.maxrave.domain.data.model.home.HomeItem
import com.maxrave.domain.data.model.metadata.Lyrics
import com.maxrave.domain.data.model.searchResult.songs.Thumbnail
import com.maxrave.domain.manager.DataStoreManager
import com.maxrave.domain.repository.HomeRepository
import com.maxrave.domain.repository.LyricsCanvasRepository
import com.maxrave.domain.repository.SearchRepository
import com.maxrave.domain.repository.SongRepository
import com.maxrave.domain.repository.StreamRepository
import com.maxrave.domain.utils.Resource
import com.maxrave.logger.Logger
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.IO
import kotlinx.coroutines.SupervisorJob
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

/** Swift-friendly immutable track model shared across Home, Search, Library, and Now Playing. */
data class KanyonTrack(
    val videoId: String,
    val title: String,
    val artist: String,
    val album: String,
    val thumbnailUrl: String,
    val durationSeconds: Int,
    val isVideo: Boolean,
    val isLiked: Boolean,
    val isExplicit: Boolean,
)

/** Swift-friendly Home shelf containing a section header and its tracks. */
data class KanyonSection(
    val title: String,
    val tracks: List<KanyonTrack>,
)

/** Swift-friendly lyric line (timed or plain). */
data class KanyonLyricLine(
    val startTimeMs: Long,
    val endTimeMs: Long,
    val text: String,
)

/**
 * Minimal facade over Kanyon Play's shared `core/` modules for the native SwiftUI iOS app.
 *
 * Uses callback-based main-thread delivery so Swift can call every method directly without
 * requiring SKIE or pulling Compose/Skia into the `.ipa`.
 */
object KanyonCore : KoinComponent {
    private const val TAG = "KanyonCore"
    private const val VERSION_NAME = "2.8.0"

    private val facadeScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private var initialized = false

    private val dataStoreManager: DataStoreManager by inject()
    private val homeRepository: HomeRepository by inject()
    private val searchRepository: SearchRepository by inject()
    private val songRepository: SongRepository by inject()
    private val streamRepository: StreamRepository by inject()
    private val lyricsCanvasRepository: LyricsCanvasRepository by inject()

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
            // Keep service scope initialized on iOS.
            getKoin().get<CoroutineScope>(named(SERVICE_SCOPE))
            Logger.i(TAG, "KanyonCore initialized")
        }.onFailure { err ->
            initialized = false
            Logger.e(TAG, "Failed to initialize KanyonCore", err)
        }
    }

    fun fetchHome(completion: (List<KanyonSection>, String?) -> Unit) {
        ensureInitialized()
        facadeScope.launch {
            runCatching {
                val res = homeRepository.getHomeData(
                    params = null,
                    viewString = "views",
                    songString = "Song",
                ).firstOrNull()
                when (res) {
                    is Resource.Success -> {
                        val items = res.data?.second.orEmpty()
                        items.mapNotNull { it.toKanyonSection() }
                    }
                    is Resource.Error -> throw IllegalStateException(res.message ?: "Failed to load home feed")
                    null -> emptyList()
                }
            }.onSuccess { sections ->
                withContext(Dispatchers.Main) { completion(sections, null) }
            }.onFailure { err ->
                Logger.e(TAG, "fetchHome failed", err)
                withContext(Dispatchers.Main) { completion(emptyList(), err.message ?: "Network error") }
            }
        }
    }

    fun search(query: String, completion: (List<KanyonTrack>, List<KanyonTrack>, String?) -> Unit) {
        ensureInitialized()
        val trimmed = query.trim()
        if (trimmed.isEmpty()) {
            completion(emptyList(), emptyList(), null)
            return
        }
        facadeScope.launch {
            runCatching {
                val songsRes = searchRepository.getSearchDataSong(trimmed).firstOrNull()
                val videosRes = searchRepository.getSearchDataVideo(trimmed).firstOrNull()

                val songs = (songsRes as? Resource.Success)?.data.orEmpty().map { song ->
                    KanyonTrack(
                        videoId = song.videoId,
                        title = song.title.orEmpty(),
                        artist = song.artists.orEmpty().joinToString(", ") { it.name },
                        album = song.album?.name.orEmpty(),
                        thumbnailUrl = pickBestSquareThumbnail(song.thumbnails),
                        durationSeconds = song.durationSeconds ?: 0,
                        isVideo = false,
                        isLiked = false,
                        isExplicit = song.isExplicit == true,
                    )
                }

                val videos = (videosRes as? Resource.Success)?.data.orEmpty().map { video ->
                    KanyonTrack(
                        videoId = video.videoId,
                        title = video.title,
                        artist = video.artists.orEmpty().joinToString(", ") { it.name },
                        album = "",
                        // Keep original 16:9 video thumbnail untouched (no square crop rewrite).
                        thumbnailUrl = pickOriginalThumbnail(video.thumbnails),
                        durationSeconds = video.durationSeconds ?: 0,
                        isVideo = true,
                        isLiked = false,
                        isExplicit = false,
                    )
                }

                Pair(songs, videos)
            }.onSuccess { (songs, videos) ->
                withContext(Dispatchers.Main) { completion(songs, videos, null) }
            }.onFailure { err ->
                Logger.e(TAG, "search failed", err)
                withContext(Dispatchers.Main) { completion(emptyList(), emptyList(), err.message ?: "Search failed") }
            }
        }
    }

    fun fetchLikedSongs(completion: (List<KanyonTrack>) -> Unit) {
        ensureInitialized()
        facadeScope.launch {
            val tracks = runCatching {
                songRepository.getLikedSongs().first().map { entity ->
                    KanyonTrack(
                        videoId = entity.videoId,
                        title = entity.title,
                        artist = entity.artistName.orEmpty().joinToString(", "),
                        album = entity.albumName.orEmpty(),
                        thumbnailUrl = rewriteSquareUrl(entity.thumbnails.orEmpty()),
                        durationSeconds = entity.durationSeconds,
                        isVideo = entity.videoType.contains("ATV", ignoreCase = true).not() &&
                            entity.videoType.contains("OMV", ignoreCase = true),
                        isLiked = true,
                        isExplicit = entity.isExplicit,
                    )
                }
            }.getOrElse { err ->
                Logger.e(TAG, "fetchLikedSongs failed", err)
                emptyList()
            }
            withContext(Dispatchers.Main) { completion(tracks) }
        }
    }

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
                true
            }.getOrElse { err ->
                Logger.e(TAG, "toggleLike failed", err)
                false
            }
            withContext(Dispatchers.Main) { completion(ok) }
        }
    }

    fun resolveStreamUrl(videoId: String, completion: (String?, String?) -> Unit) {
        ensureInitialized()
        facadeScope.launch {
            runCatching {
                streamRepository.getStream(
                    dataStoreManager = dataStoreManager,
                    videoId = videoId,
                    isDownloading = false,
                    isVideo = false,
                    muxed = false,
                    audioMimeType = "audio/mp4",
                ).firstOrNull()
            }.onSuccess { url ->
                withContext(Dispatchers.Main) {
                    if (url.isNullOrBlank()) {
                        completion(null, "No playable audio stream found")
                    } else {
                        completion(url, null)
                    }
                }
            }.onFailure { err ->
                Logger.e(TAG, "resolveStreamUrl failed for $videoId", err)
                withContext(Dispatchers.Main) { completion(null, err.message ?: "Stream error") }
            }
        }
    }

    fun fetchLyrics(
        videoId: String,
        title: String,
        artist: String,
        durationSeconds: Int,
        useSpotifyLyrics: Boolean,
        completion: (List<KanyonLyricLine>, Boolean) -> Unit,
    ) {
        ensureInitialized()
        facadeScope.launch {
            val lyrics: Lyrics? = runCatching {
                if (useSpotifyLyrics && dataStoreManager.spdc.first().isNotBlank()) {
                    val sp = lyricsCanvasRepository.getSpotifyLyrics(
                        dataStoreManager = dataStoreManager,
                        query = "$title $artist",
                        duration = durationSeconds.takeIf { it > 0 },
                        title = title,
                        artists = artist.split(", ").filter { it.isNotBlank() },
                    ).firstOrNull()
                    if (sp is Resource.Success && !sp.data?.lines.isNullOrEmpty()) {
                        return@runCatching sp.data
                    }
                }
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
                KanyonLyricLine(
                    startTimeMs = line.startTimeMs.toLongOrNull() ?: 0L,
                    endTimeMs = line.endTimeMs.toLongOrNull() ?: 0L,
                    text = line.words,
                )
            }
            val isSynced = lyrics?.syncType?.contains("LINE", ignoreCase = true) == true
            withContext(Dispatchers.Main) { completion(lines, isSynced) }
        }
    }

    fun fetchCanvasUrl(videoId: String, durationSeconds: Int, completion: (String?) -> Unit) {
        ensureInitialized()
        facadeScope.launch {
            val url = runCatching {
                if (dataStoreManager.spotifyCanvas.first() != DataStoreManager.TRUE) return@runCatching null
                val res = lyricsCanvasRepository.getCanvas(
                    dataStoreManager = dataStoreManager,
                    videoId = videoId,
                    duration = durationSeconds,
                ).firstOrNull()
                (res as? Resource.Success)?.data?.takeIf { it.isVideo }?.canvasUrl
            }.getOrNull()
            withContext(Dispatchers.Main) { completion(url) }
        }
    }

    fun saveYouTubeCookie(cookie: String, completion: (Boolean) -> Unit) {
        ensureInitialized()
        facadeScope.launch {
            val ok = runCatching {
                dataStoreManager.setCookie(cookie.trim(), pageId = null, authUser = 0)
                dataStoreManager.setLoggedIn(true)
                true
            }.getOrDefault(false)
            withContext(Dispatchers.Main) { completion(ok) }
        }
    }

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

    fun logoutYouTube(completion: () -> Unit) {
        ensureInitialized()
        facadeScope.launch {
            runCatching {
                dataStoreManager.setCookie("", pageId = null, authUser = 0)
                dataStoreManager.setLoggedIn(false)
            }
            withContext(Dispatchers.Main) { completion() }
        }
    }

    fun saveSpotifyCookie(spdc: String, completion: (Boolean) -> Unit) {
        ensureInitialized()
        facadeScope.launch {
            val ok = runCatching {
                dataStoreManager.setSpdc(spdc.trim())
                true
            }.getOrDefault(false)
            withContext(Dispatchers.Main) { completion(ok) }
        }
    }

    fun isSpotifyLoggedIn(completion: (Boolean) -> Unit) {
        ensureInitialized()
        facadeScope.launch {
            val logged = runCatching { dataStoreManager.spdc.first().isNotBlank() }.getOrDefault(false)
            withContext(Dispatchers.Main) { completion(logged) }
        }
    }

    fun logoutSpotify(completion: () -> Unit) {
        ensureInitialized()
        facadeScope.launch {
            runCatching {
                dataStoreManager.setSpdc("")
            }
            withContext(Dispatchers.Main) { completion() }
        }
    }

    fun setSpotifyLyricsEnabled(enabled: Boolean) {
        ensureInitialized()
        facadeScope.launch { runCatching { dataStoreManager.setSpotifyLyrics(enabled) } }
    }

    fun setSpotifyCanvasEnabled(enabled: Boolean) {
        ensureInitialized()
        facadeScope.launch { runCatching { dataStoreManager.setSpotifyCanvas(enabled) } }
    }

    fun getSpotifyPreferences(completion: (Boolean, Boolean) -> Unit) {
        ensureInitialized()
        facadeScope.launch {
            val lyrics = runCatching { dataStoreManager.spotifyLyrics.first() == DataStoreManager.TRUE }.getOrDefault(false)
            val canvas = runCatching { dataStoreManager.spotifyCanvas.first() == DataStoreManager.TRUE }.getOrDefault(false)
            withContext(Dispatchers.Main) { completion(lyrics, canvas) }
        }
    }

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
            val vid = item?.videoId?.takeIf { it.isNotBlank() } ?: return@mapNotNull null
            val isVid = item.videoType?.contains("OMV", ignoreCase = true) == true
            KanyonTrack(
                videoId = vid,
                title = item.title,
                artist = item.artists.orEmpty().joinToString(", ") { it.name },
                album = item.album?.name.orEmpty(),
                thumbnailUrl = if (isVid) pickOriginalThumbnail(item.thumbnails) else pickBestSquareThumbnail(item.thumbnails),
                durationSeconds = item.durationSeconds ?: 0,
                isVideo = isVid,
                isLiked = false,
                isExplicit = item.isExplicit == true,
            )
        }
        if (tracks.isEmpty()) return null
        return KanyonSection(title = title, tracks = tracks)
    }

    private fun pickBestSquareThumbnail(thumbnails: List<Thumbnail>?): String {
        val url = thumbnails?.lastOrNull()?.url.orEmpty()
        return rewriteSquareUrl(url)
    }

    private fun pickOriginalThumbnail(thumbnails: List<Thumbnail>?): String {
        return thumbnails?.lastOrNull()?.url.orEmpty()
    }

    private fun rewriteSquareUrl(url: String): String {
        if (url.isBlank()) return url
        return if (url.contains("lh3.googleusercontent.com") || url.contains("yt3.ggpht.com")) {
            url.replace(Regex("=w\\d+-h\\d+[^?&#]*"), "=w544-h544-l90-rj")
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
