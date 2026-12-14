package com.maxrave.simpmusic.performance

import android.app.ActivityManager
import android.content.Context
import android.content.SharedPreferences

@Volatile
var kanyonAndroidAppContext: Context? = null

actual fun detectPlatformHardwareInfo(): HardwareInfo {
    val context = kanyonAndroidAppContext
    val activityManager = context?.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
    val memInfo = ActivityManager.MemoryInfo()
    val totalMem =
        if (activityManager != null) {
            activityManager.getMemoryInfo(memInfo)
            memInfo.totalMem
        } else {
            Runtime.getRuntime().maxMemory()
        }
    val isLowRam = activityManager?.isLowRamDevice ?: false
    val cores = Runtime.getRuntime().availableProcessors().coerceAtLeast(1)
    return HardwareInfo(
        totalRamBytes = totalMem,
        processorCount = cores,
        isLowRamFlag = isLowRam,
        deviceModel = android.os.Build.MODEL ?: "",
    )
}

actual fun isLegacyHardwareModel(info: HardwareInfo): Boolean =
    info.processorCount <= 4 && info.totalRamBytes <= 3_758_096_384L

internal actual object KanyonPreferences {
    private const val PREFS_NAME = "kanyon_play_prefs"

    private val prefs: SharedPreferences?
        get() = kanyonAndroidAppContext?.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    actual fun getString(key: String, default: String?): String? =
        prefs?.getString(key, default) ?: default

    actual fun putString(key: String, value: String) {
        prefs?.edit()?.putString(key, value)?.apply()
    }

    actual fun getBoolean(key: String, default: Boolean): Boolean =
        prefs?.getBoolean(key, default) ?: default

    actual fun putBoolean(key: String, value: Boolean) {
        prefs?.edit()?.putBoolean(key, value)?.apply()
    }
}
