package com.maxrave.simpmusic.performance

import java.util.prefs.Preferences

actual fun detectPlatformHardwareInfo(): HardwareInfo {
    val runtime = Runtime.getRuntime()
    val maxMem = runtime.maxMemory()
    val cores = runtime.availableProcessors().coerceAtLeast(1)
    return HardwareInfo(
        totalRamBytes = maxMem,
        processorCount = cores,
        isLowRamFlag = false,
        deviceModel = System.getProperty("os.name") ?: "Desktop",
    )
}

actual fun isLegacyHardwareModel(info: HardwareInfo): Boolean = false

internal actual object KanyonPreferences {
    private val prefs: Preferences =
        Preferences.userRoot().node("com/kanyonsix/play")

    actual fun getString(key: String, default: String?): String? =
        prefs.get(key, default)

    actual fun putString(key: String, value: String) {
        prefs.put(key, value)
    }

    actual fun getBoolean(key: String, default: Boolean): Boolean =
        prefs.getBoolean(key, default)

    actual fun putBoolean(key: String, value: Boolean) {
        prefs.putBoolean(key, value)
    }
}
