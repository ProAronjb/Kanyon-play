package com.maxrave.simpmusic.performance

import coil3.intercept.Interceptor
import coil3.request.ImageResult
import coil3.size.Dimension
import coil3.size.Size
import coil3.size.pxOrElse

/**
 * Caps decoded image dimensions according to the active [PerformanceProfile]
 * (320px on LOW_TIER to prevent iOS jetsam OOM crashes; 800px on HIGH_TIER).
 */
class HardwareTierImageInterceptor : Interceptor {
    override suspend fun intercept(chain: Interceptor.Chain): ImageResult {
        val maxPx = DevicePerformanceManager.current.maxArtworkSizePx
        val currentSize = chain.size
        val width = currentSize.width.pxOrElse { maxPx }.coerceAtMost(maxPx)
        val height = currentSize.height.pxOrElse { maxPx }.coerceAtMost(maxPx)
        val clampedSize = Size(Dimension.Pixels(width), Dimension.Pixels(height))
        return if (clampedSize != currentSize) {
            chain.withSize(clampedSize).proceed()
        } else {
            chain.proceed()
        }
    }
}
