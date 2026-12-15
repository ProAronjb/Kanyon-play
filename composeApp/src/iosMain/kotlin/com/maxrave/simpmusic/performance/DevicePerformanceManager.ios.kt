package com.maxrave.simpmusic.performance

import platform.Foundation.NSProcessInfo
import platform.Foundation.NSUserDefaults

actual fun detectPlatformHardwareInfo(): HardwareInfo =
    runCatching {
        val processInfo = NSProcessInfo.processInfo
        val totalRam = processInfo.physicalMemory.toLong()
        val cores = processInfo.processorCount.toInt().coerceAtLeast(1)
        HardwareInfo(
            totalRamBytes = totalRam,
            processorCount = cores,
            isLowRamFlag = false,
            deviceModel = "iOS",
        )
    }.getOrElse {
        HardwareInfo(
            totalRamBytes = 2L * 1024L * 1024L * 1024L,
            processorCount = 2,
            isLowRamFlag = true,
            deviceModel = "iOS",
        )
    }

actual fun isLegacyHardwareModel(info: HardwareInfo): Boolean =
    info.totalRamBytes in 1L..3_758_096_384L || info.processorCount in 1..2

internal actual object KanyonPreferences {
    private val defaults: NSUserDefaults?
        get() = runCatching { NSUserDefaults.standardUserDefaults }.getOrNull()

    actual fun getString(key: String, default: String?): String? =
        runCatching { defaults?.stringForKey(key) }.getOrNull() ?: default

    actual fun putString(key: String, value: String) {
        runCatching { defaults?.setObject(value, forKey = key) }
    }

    actual fun getBoolean(key: String, default: Boolean): Boolean =
        runCatching {
            val d = defaults ?: return default
            if (d.objectForKey(key) != null) d.boolForKey(key) else default
        }.getOrDefault(default)

    actual fun putBoolean(key: String, value: Boolean) {
        runCatching { defaults?.setBool(value, forKey = key) }
    }
}
