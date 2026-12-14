@file:OptIn(kotlinx.cinterop.ExperimentalForeignApi::class)

package com.maxrave.simpmusic.performance

import kotlinx.cinterop.alloc
import kotlinx.cinterop.memScoped
import kotlinx.cinterop.ptr
import kotlinx.cinterop.toKString
import platform.Foundation.NSProcessInfo
import platform.Foundation.NSUserDefaults
import platform.posix.uname
import platform.posix.utsname

actual fun detectPlatformHardwareInfo(): HardwareInfo {
    val processInfo = NSProcessInfo.processInfo
    val totalRam = processInfo.physicalMemory.toLong()
    val cores = processInfo.processorCount.toInt().coerceAtLeast(1)
    val model =
        memScoped {
            val sysInfo = alloc<utsname>()
            if (uname(sysInfo.ptr) == 0) {
                sysInfo.machine.toKString()
            } else {
                ""
            }
        }
    return HardwareInfo(
        totalRamBytes = totalRam,
        processorCount = cores,
        isLowRamFlag = false,
        deviceModel = model,
    )
}

actual fun isLegacyHardwareModel(info: HardwareInfo): Boolean {
    val model = info.deviceModel
    if (model.isBlank()) return false
    // iPhone 6s/SE (iPhone8,x), iPhone 7 / 7 Plus (iPhone9,x), iPhone 8 / X (iPhone10,x)
    return model.startsWith("iPhone7,") ||
        model.startsWith("iPhone8,") ||
        model.startsWith("iPhone9,") ||
        model.startsWith("iPhone10,") ||
        model.startsWith("iPad6,") ||
        model.startsWith("iPad7,")
}

internal actual object KanyonPreferences {
    private val defaults = NSUserDefaults.standardUserDefaults

    actual fun getString(key: String, default: String?): String? =
        defaults.stringForKey(key) ?: default

    actual fun putString(key: String, value: String) {
        defaults.setObject(value, forKey = key)
    }

    actual fun getBoolean(key: String, default: Boolean): Boolean =
        if (defaults.objectForKey(key) != null) defaults.boolForKey(key) else default

    actual fun putBoolean(key: String, value: Boolean) {
        defaults.setBool(value, forKey = key)
    }
}
