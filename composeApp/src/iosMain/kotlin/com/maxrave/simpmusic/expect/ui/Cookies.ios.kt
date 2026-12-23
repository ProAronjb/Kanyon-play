@file:OptIn(kotlinx.cinterop.ExperimentalForeignApi::class)

package com.maxrave.simpmusic.expect.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.interop.UIKitView
import androidx.compose.ui.unit.dp
import com.maxrave.simpmusic.expect.openUrl
import com.maxrave.simpmusic.webViewLinkBridge
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import platform.Foundation.*
import platform.WebKit.*
import platform.darwin.NSObject

private object IosCookies : WebViewCookieManager {
    private var cookies: List<NSHTTPCookie> = emptyList()
    private var manualCookieHeader: String = ""

    fun setManualCookie(header: String) {
        manualCookieHeader = header.trim()
    }

    fun hasYouTubeAuthCookie(): Boolean =
        cookies.any { cookie ->
            val domain = cookie.domain.lowercase()
            val name = cookie.name
            (domain.contains("youtube.com") || domain.contains("google.com")) &&
                (name == "SAPISID" || name == "__Secure-3PAPISID" || name == "SID") &&
                cookie.value.isNotBlank()
        }

    fun refresh(onDone: () -> Unit = {}) {
        WKWebsiteDataStore.defaultDataStore().httpCookieStore.getAllCookies { values ->
            val list = values.orEmpty().filterIsInstance<NSHTTPCookie>()
            cookies = list
            // Sync WKWebView cookies into shared HTTPCookieStorage for Ktor / Darwin engine requests.
            val shared = NSHTTPCookieStorage.sharedHTTPCookieStorage
            list.forEach { cookie ->
                runCatching { shared.setCookie(cookie) }
            }
            onDone()
        }
    }

    override fun getCookie(url: String): String {
        if (manualCookieHeader.isNotBlank()) return manualCookieHeader
        val host = NSURL.URLWithString(url)?.host.orEmpty()
        return cookies
            .filter { host == it.domain.trimStart('.') || host.endsWith("." + it.domain.trimStart('.')) }
            .joinToString("; ") { "${it.name}=${it.value}" }
    }

    override fun removeAllCookies() {
        cookies = emptyList()
        manualCookieHeader = ""
        val store = WKWebsiteDataStore.defaultDataStore().httpCookieStore
        store.getAllCookies { values ->
            values.orEmpty().filterIsInstance<NSHTTPCookie>().forEach { store.deleteCookie(it, null) }
        }
        val shared = NSHTTPCookieStorage.sharedHTTPCookieStorage
        shared.cookies?.filterIsInstance<NSHTTPCookie>()?.forEach {
            runCatching { shared.deleteCookie(it) }
        }
    }
}

actual fun createWebViewCookieManager(): WebViewCookieManager = IosCookies

@Composable
actual fun PlatformWebView(
    state: MutableState<WebViewState>,
    initUrl: String,
    aboveContent: @Composable BoxScope.() -> Unit,
    clearCookies: Boolean,
    onPageFinished: (String) -> Unit,
) {
    val callback by rememberUpdatedState(onPageFinished)
    var showImportDialog by remember { mutableStateOf(false) }
    var cookieInput by remember { mutableStateOf("") }
    val isGoogleOrYouTube =
        initUrl.contains("accounts.google.com", ignoreCase = true) ||
            initUrl.contains("youtube.com", ignoreCase = true)

    val delegate =
        remember {
            object : NSObject(), WKNavigationDelegateProtocol {
                @kotlinx.cinterop.ObjCSignatureOverride
                override fun webView(webView: WKWebView, didStartProvisionalNavigation: WKNavigation?) {
                    state.value = WebViewState.Loading(0)
                }

                @kotlinx.cinterop.ObjCSignatureOverride
                override fun webView(webView: WKWebView, didFinishNavigation: WKNavigation?) {
                    IosCookies.refresh {
                        state.value = WebViewState.Finished
                        val currentUrl = webView.URL?.absoluteString.orEmpty()
                        if (isGoogleOrYouTube && IosCookies.hasYouTubeAuthCookie() &&
                            currentUrl.contains("youtube.com", ignoreCase = true)
                        ) {
                            callback("https://music.youtube.com")
                        } else {
                            callback(currentUrl)
                        }
                    }
                }
            }
        }
    val linkSafeDelegate = remember(delegate) { webViewLinkBridge?.wrap(delegate) ?: delegate }

    Box(Modifier.fillMaxSize()) {
        UIKitView(
            factory = {
                val config =
                    WKWebViewConfiguration().apply {
                        websiteDataStore = WKWebsiteDataStore.defaultDataStore()
                        preferences.javaScriptEnabled = true
                    }
                WKWebView(frame = kotlinx.cinterop.cValue { }, configuration = config).apply {
                    navigationDelegate = linkSafeDelegate
                    // Clean standard mobile Safari UA (no embedded WebView markers) matching iOS 15.8.
                    customUserAgent =
                        "Mozilla/5.0 (iPhone; CPU iPhone OS 15_8 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/15.6.6 Mobile/15E148 Safari/604.1"
                    val request = NSURLRequest(NSURL.URLWithString(initUrl)!!)
                    if (clearCookies) {
                        val store = WKWebsiteDataStore.defaultDataStore()
                        store.removeDataOfTypes(WKWebsiteDataStore.allWebsiteDataTypes(), NSDate.distantPast) {
                            loadRequest(request)
                        }
                    } else {
                        loadRequest(request)
                    }
                }
            },
            modifier = Modifier.fillMaxSize(),
            onRelease = {
                it.stopLoading()
                it.navigationDelegate = null
            },
        )
        if (isGoogleOrYouTube) {
            Row(
                modifier =
                    Modifier
                        .align(Alignment.BottomCenter)
                        .fillMaxWidth()
                        .background(Color(0xEE121212))
                        .padding(horizontal = 12.dp, vertical = 10.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Button(
                    onClick = { showImportDialog = true },
                    shape = RoundedCornerShape(8.dp),
                ) {
                    Text("Paste Cookie")
                }
            }
        }
        aboveContent()
    }

    if (showImportDialog) {
        AlertDialog(
            onDismissRequest = { showImportDialog = false },
            title = { Text("Import YouTube Cookie") },
            text = {
                OutlinedTextField(
                    value = cookieInput,
                    onValueChange = { cookieInput = it },
                    label = { Text("Paste Cookie header") },
                    singleLine = false,
                    maxLines = 4,
                )
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        if (cookieInput.isNotBlank()) {
                            IosCookies.setManualCookie(cookieInput)
                            state.value = WebViewState.Finished
                            callback("https://music.youtube.com")
                        }
                        showImportDialog = false
                    },
                ) {
                    Text("Save")
                }
            },
            dismissButton = {
                TextButton(onClick = { showImportDialog = false }) {
                    Text("Cancel")
                }
            },
        )
    }
}

@Composable
actual fun DiscordWebView(
    state: MutableState<WebViewState>,
    aboveContent: @Composable BoxScope.() -> Unit,
    onLoginDone: (String) -> Unit,
) {
    // Discord Rich Presence removed in Kanyon Play.
    Box(Modifier.fillMaxSize()) {
        aboveContent()
    }
}
