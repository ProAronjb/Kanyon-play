@file:OptIn(kotlinx.cinterop.ExperimentalForeignApi::class)
package com.maxrave.simpmusic.expect

import platform.Network.*
import platform.darwin.dispatch_get_main_queue

private object Connectivity {
    var unmetered = false
    private var monitor: Any? = null
    init {
        runCatching {
            val m = nw_path_monitor_create()
            nw_path_monitor_set_update_handler(m) { path ->
                unmetered = path != null && nw_path_get_status(path) == nw_path_status_satisfied &&
                    !nw_path_is_expensive(path) && !nw_path_is_constrained(path)
            }
            nw_path_monitor_set_queue(m, dispatch_get_main_queue())
            nw_path_monitor_start(m)
            monitor = m
        }
    }
}

actual fun isOnUnmeteredNetwork(): Boolean = Connectivity.unmetered
