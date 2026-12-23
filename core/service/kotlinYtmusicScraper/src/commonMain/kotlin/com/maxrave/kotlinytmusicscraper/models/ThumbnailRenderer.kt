package com.maxrave.kotlinytmusicscraper.models

import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonNames

@OptIn(ExperimentalSerializationApi::class)
@Serializable
data class ThumbnailRenderer(
    @JsonNames("croppedSquareThumbnailRenderer")
    val musicThumbnailRenderer: MusicThumbnailRenderer?,
    val musicAnimatedThumbnailRenderer: MusicAnimatedThumbnailRenderer?,
    val croppedSquareThumbnailRenderer: MusicThumbnailRenderer?,
) {
    @Serializable
    data class MusicThumbnailRenderer(
        val thumbnail: Thumbnails,
        val thumbnailCrop: String?,
        val thumbnailScale: String?,
    ) {
        fun getThumbnailUrl(): String? {
            val raw = thumbnail.thumbnails.lastOrNull()?.url ?: return null
            return raw.replace(SQUARE_THUMB_REGEX, "=w544-h544-l90-rj")
        }

        private companion object {
            // Rewrite small square cover URLs (=w60-h60-l90-rj, =w120-h120-l90-rj, etc.) to crisp 544px
            // while leaving non-square 16:9 video thumbnails completely untouched.
            val SQUARE_THUMB_REGEX = Regex("""=w(60|120|180|226)-h\1(?:-l\d+-rj)?$""")
        }
    }

    @Serializable
    data class MusicAnimatedThumbnailRenderer(
        val animatedThumbnail: Thumbnails,
        val backupRenderer: MusicThumbnailRenderer,
    )
}