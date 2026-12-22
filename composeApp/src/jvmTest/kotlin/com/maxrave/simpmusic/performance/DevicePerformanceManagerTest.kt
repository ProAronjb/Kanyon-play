package com.maxrave.simpmusic.performance

import kotlin.test.AfterTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class DevicePerformanceManagerTest {
    @AfterTest
    fun resetOverride() {
        DevicePerformanceManager.setOverride(PerformanceOverride.AUTO)
    }

    @Test
    fun lowEndOverrideForcesLowTierProfile() {
        DevicePerformanceManager.setOverride(PerformanceOverride.LOW_END)
        val profile = DevicePerformanceManager.current
        assertEquals(HardwareTier.LOW_TIER, profile.effectiveTier)
        assertTrue(profile.isLowTier)
        assertFalse(profile.enableBlur)
        assertFalse(profile.enableDynamicAmbientGlow)
        assertFalse(profile.enableFullAudioPrefetch)
        assertEquals(600, profile.maxArtworkSizePx)
        assertEquals(48L * 1024L * 1024L, profile.imageMemoryCacheMaxBytes)
    }

    @Test
    fun highQualityOverrideForcesHighTierProfile() {
        DevicePerformanceManager.setOverride(PerformanceOverride.HIGH_QUALITY)
        val profile = DevicePerformanceManager.current
        assertEquals(HardwareTier.HIGH_TIER, profile.effectiveTier)
        assertFalse(profile.isLowTier)
        assertTrue(profile.enableBlur)
        assertTrue(profile.enableDynamicAmbientGlow)
        assertTrue(profile.enableFullAudioPrefetch)
        assertEquals(800, profile.maxArtworkSizePx)
        assertEquals(128L * 1024L * 1024L, profile.imageMemoryCacheMaxBytes)
    }
}
