package com.maxrave.simpmusic.performance

import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

enum class HardwareTier {
    LOW_TIER,
    HIGH_TIER,
}

enum class PerformanceOverride(
    val key: String,
    val label: String,
) {
    AUTO("auto", "Auto"),
    LOW_END("low_end", "Battery / Low-End"),
    HIGH_QUALITY("high_quality", "High Quality"),
    ;

    companion object {
        fun fromKey(key: String?): PerformanceOverride =
            entries.firstOrNull { it.key == key } ?: AUTO
    }
}

data class HardwareInfo(
    val totalRamBytes: Long,
    val processorCount: Int,
    val isLowRamFlag: Boolean = false,
    val deviceModel: String = "",
) {
    val totalRamGb: Double
        get() = totalRamBytes.toDouble() / (1024.0 * 1024.0 * 1024.0)
}

data class PerformanceProfile(
    val effectiveTier: HardwareTier,
    val detectedTier: HardwareTier,
    val overrideMode: PerformanceOverride,
    val hardwareInfo: HardwareInfo,
) {
    val isLowTier: Boolean
        get() = effectiveTier == HardwareTier.LOW_TIER

    val enableBlur: Boolean
        get() = !isLowTier

    val enableDynamicAmbientGlow: Boolean
        get() = !isLowTier

    val maxArtworkSizePx: Int
        get() = if (isLowTier) 600 else 800

    val imageMemoryCacheMaxBytes: Long
        get() = if (isLowTier) 48L * 1024L * 1024L else 128L * 1024L * 1024L

    val enableFullAudioPrefetch: Boolean
        get() = !isLowTier

    val lowTierTranslucentSurface: Color
        get() = Color(0xCC000000)
}

expect fun detectPlatformHardwareInfo(): HardwareInfo

expect fun isLegacyHardwareModel(info: HardwareInfo): Boolean

internal expect object KanyonPreferences {
    fun getString(key: String, default: String? = null): String?

    fun putString(key: String, value: String)

    fun getBoolean(key: String, default: Boolean = false): Boolean

    fun putBoolean(key: String, value: Boolean)
}

object DevicePerformanceManager {
    private const val KEY_OVERRIDE = "performance_profile_override"
    private const val LOW_TIER_RAM_THRESHOLD_BYTES = 3_758_096_384L // 3.5 GiB

    private val hardwareInfo: HardwareInfo by lazy { detectPlatformHardwareInfo() }

    val detectedTier: HardwareTier by lazy {
        classifyHardware(hardwareInfo)
    }

    private val _profile = MutableStateFlow(buildProfile(loadOverride()))
    val profile: StateFlow<PerformanceProfile> = _profile.asStateFlow()

    val current: PerformanceProfile
        get() = _profile.value

    fun initialize() {
        _profile.value = buildProfile(loadOverride())
    }

    fun setOverride(mode: PerformanceOverride) {
        KanyonPreferences.putString(KEY_OVERRIDE, mode.key)
        _profile.value = buildProfile(mode)
    }

    private fun loadOverride(): PerformanceOverride =
        PerformanceOverride.fromKey(
            KanyonPreferences.getString(KEY_OVERRIDE, PerformanceOverride.LOW_END.key),
        )

    private fun classifyHardware(info: HardwareInfo): HardwareTier {
        if (info.isLowRamFlag) return HardwareTier.LOW_TIER
        if (info.totalRamBytes in 1L..LOW_TIER_RAM_THRESHOLD_BYTES) return HardwareTier.LOW_TIER
        if (info.processorCount in 1..2) return HardwareTier.LOW_TIER
        if (isLegacyHardwareModel(info)) return HardwareTier.LOW_TIER
        return HardwareTier.HIGH_TIER
    }

    private fun buildProfile(overrideMode: PerformanceOverride): PerformanceProfile {
        val effective =
            when (overrideMode) {
                PerformanceOverride.AUTO -> detectedTier
                PerformanceOverride.LOW_END -> HardwareTier.LOW_TIER
                PerformanceOverride.HIGH_QUALITY -> HardwareTier.HIGH_TIER
            }
        return PerformanceProfile(
            effectiveTier = effective,
            detectedTier = detectedTier,
            overrideMode = overrideMode,
            hardwareInfo = hardwareInfo,
        )
    }
}

val LocalPerformanceProfile =
    staticCompositionLocalOf {
        DevicePerformanceManager.current
    }
