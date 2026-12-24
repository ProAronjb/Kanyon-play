import Foundation
import UIKit
import WebKit

/// Hidden `WKWebView` YouTube Music playback engine (Kaset-style split architecture).
///
/// Shares the signed-in session and cookies with `YouTubeLoginWebView` via
/// `WKWebsiteDataStore.default()`, keeps audio alive across lock/background transitions,
/// strips player ad payloads, tunes quality to audio-first (`tiny`–`small`) for 1 Mbps
/// networks, and exposes clean `@MainActor` controls for native SwiftUI views.
///
/// Strictly iOS 15.0+ and Swift 6 concurrency-safe (zero `NSLock` in `async`, zero `withLock`).
@MainActor
final class KanyonWebAudioEngine: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
    enum PlayerState: Int, Sendable {
        case unstarted = -1
        case ended = 0
        case playing = 1
        case paused = 2
        case buffering = 3
        case cued = 5
    }

    /// Weak forwarding wrapper so `WKUserContentController` does not retain `KanyonWebAudioEngine`.
    private final class WeakMessageProxy: NSObject, WKScriptMessageHandler {
        weak var target: KanyonWebAudioEngine?

        init(_ target: KanyonWebAudioEngine) {
            self.target = target
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            target?.userContentController(userContentController, didReceive: message)
        }
    }

    static let desktopSafariUserAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"

    private static let handlerName = "kanyonAudio"
    private static let homeURL = URL(string: "https://music.youtube.com/")!

    let webView: WKWebView

    var onTimeUpdate: ((Double, Double) -> Void)?
    var onStateChange: ((PlayerState) -> Void)?
    var onTrackEnded: (() -> Void)?
    var onError: ((String) -> Void)?

    private var hasPrewarmed = false
    private var shouldBePlaying = false
    private var currentVideoId = ""
    private var currentTitle = ""
    private var currentArtist = ""
    private var currentArtworkUrl = ""
    private var pendingWatchAutoPlay = false
    private var hasRetriedWatch = false
    private var hasEnteredActiveState = false
    private var loggedFirstPlaying = false
    private var tapStartTime: Date?
    private var lastReportedState: PlayerState = .unstarted
    private var endedDispatchedForVideoId = ""
    private var watchdogTask: Task<Void, Never>?
    private var backgroundResumeTask: Task<Void, Never>?

    override init() {
        let contentController = WKUserContentController()
        let script = WKUserScript(
            source: Self.bootstrapScript,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        contentController.addUserScript(script)

        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.userContentController = contentController
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.defaultWebpagePreferences.allowsContentJavaScript = true

        let wv = WKWebView(frame: CGRect(x: 0, y: 0, width: 1, height: 1), configuration: config)
        wv.customUserAgent = Self.desktopSafariUserAgent
        wv.isOpaque = false
        wv.backgroundColor = .clear
        wv.scrollView.isScrollEnabled = false
        self.webView = wv

        super.init()

        contentController.add(WeakMessageProxy(self), name: Self.handlerName)
        wv.navigationDelegate = self

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleDidEnterBackground),
            name: UIApplication.didEnterBackgroundNotification,
            object: nil
        )
    }

    /// Pre-warms the hidden `music.youtube.com` web player once at app launch.
    func prewarm() {
        guard !hasPrewarmed else { return }
        hasPrewarmed = true
        AppDiagnosticsLog.shared.log("WebAudio", "Pre-warming hidden WKWebView on music.youtube.com")
        webView.load(URLRequest(url: Self.homeURL))
    }

    /// Loads and starts playback for a YouTube Music video ID.
    /// Uses `#movie_player.loadVideoById` directly when mounted for sub-second switching;
    /// otherwise navigates once to `https://music.youtube.com/watch?v=<videoId>`.
    func loadAndPlay(videoId: String, title: String, artist: String, artworkUrl: String) {
        let cleanedId = videoId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedId.isEmpty else {
            onError?("Invalid track ID")
            return
        }

        watchdogTask?.cancel()
        hasPrewarmed = true
        currentVideoId = cleanedId
        currentTitle = title
        currentArtist = artist
        currentArtworkUrl = artworkUrl
        shouldBePlaying = true
        hasRetriedWatch = false
        hasEnteredActiveState = false
        loggedFirstPlaying = false
        endedDispatchedForVideoId = ""
        lastReportedState = .buffering
        tapStartTime = Date()

        onStateChange?(.buffering)
        updateWebMediaMetadata(title: title, artist: artist, artworkUrl: artworkUrl)

        let idLiteral = Self.jsStringLiteral(cleanedId)
        let titleLiteral = Self.jsStringLiteral(title)
        let artistLiteral = Self.jsStringLiteral(artist)
        let artworkLiteral = Self.jsStringLiteral(artworkUrl)

        let js = """
        (function() {
            if (!window.__kanyon) return 'not_ready';
            return window.__kanyon.loadAndPlay(\(idLiteral), \(titleLiteral), \(artistLiteral), \(artworkLiteral));
        })();
        """

        webView.evaluateJavaScript(js) { [weak self] result, error in
            guard let self, self.currentVideoId == cleanedId else { return }
            let status = (result as? String) ?? "not_ready"
            if let error {
                AppDiagnosticsLog.shared.log("WebAudio", "loadAndPlay JS eval failed: \(error.localizedDescription)")
            }
            if status == "loaded_direct" {
                self.pendingWatchAutoPlay = false
                AppDiagnosticsLog.shared.log("WebAudio", "Direct #movie_player.loadVideoById(\(cleanedId))")
            } else {
                AppDiagnosticsLog.shared.log("WebAudio", "Player not mounted yet; navigating to watch?v=\(cleanedId)")
                self.navigateToWatchPage(videoId: cleanedId)
            }
            self.startWatchdog(for: cleanedId)
        }
    }

    func play() {
        shouldBePlaying = true
        evaluateVoid("window.__kanyon && window.__kanyon.play();")
    }

    func pause() {
        shouldBePlaying = false
        backgroundResumeTask?.cancel()
        watchdogTask?.cancel()
        evaluateVoid("window.__kanyon && window.__kanyon.pause();")
    }

    func seek(to seconds: Double) {
        let safeSeconds = max(0, seconds.isFinite ? seconds : 0)
        evaluateVoid("window.__kanyon && window.__kanyon.seek(\(safeSeconds));")
    }

    /// Reloads the hidden `music.youtube.com` session after login, logout, or Brand Account switching.
    func reloadSession() {
        watchdogTask?.cancel()
        backgroundResumeTask?.cancel()
        shouldBePlaying = false
        pendingWatchAutoPlay = false
        hasRetriedWatch = false
        hasEnteredActiveState = false
        currentVideoId = ""
        endedDispatchedForVideoId = ""
        lastReportedState = .unstarted
        hasPrewarmed = true
        AppDiagnosticsLog.shared.log("WebAudio", "Reloading hidden WKWebView session")
        webView.load(URLRequest(url: Self.homeURL))
    }

    /// Executes `fetch('/getAccountSwitcherEndpoint', { credentials: 'include' })` inside the live
    /// `music.youtube.com` `WKWebView` so Brand Account discovery uses the exact browser cookies.
    func fetchAccountsViaWebView() async -> String? {
        guard let host = webView.url?.host?.lowercased(), host.contains("music.youtube.com") else {
            AppDiagnosticsLog.shared.log("WebAudio", "fetchAccountsViaWebView skipped (not on music.youtube.com)")
            return nil
        }
        let body = """
        const r = await fetch('https://music.youtube.com/getAccountSwitcherEndpoint', {
            method: 'GET',
            credentials: 'include',
            headers: { 'Accept': '*/*' }
        });
        if (!r.ok) { return ''; }
        return await r.text();
        """
        do {
            let result = try await webView.callAsyncJavaScript(body, arguments: [:], in: nil, contentWorld: .page)
            if let text = result as? String, !text.isEmpty {
                AppDiagnosticsLog.shared.log("WebAudio", "fetchAccountsViaWebView got \(text.count) chars")
                return text
            }
            AppDiagnosticsLog.shared.log("WebAudio", "fetchAccountsViaWebView returned empty response")
            return nil
        } catch {
            AppDiagnosticsLog.shared.log("WebAudio", "fetchAccountsViaWebView error: \(error.localizedDescription)")
            return nil
        }
    }

    // MARK: - Private Helpers

    private func navigateToWatchPage(videoId: String) {
        guard let encoded = videoId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://music.youtube.com/watch?v=\(encoded)") else {
            onError?("Invalid watch URL")
            return
        }
        pendingWatchAutoPlay = true
        webView.load(URLRequest(url: url))
    }

    private func startWatchdog(for videoId: String) {
        watchdogTask?.cancel()
        watchdogTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            guard !Task.isCancelled, let self else { return }
            guard self.shouldBePlaying, self.currentVideoId == videoId, !self.hasEnteredActiveState else { return }

            if !self.hasRetriedWatch {
                self.hasRetriedWatch = true
                AppDiagnosticsLog.shared.log("WebAudio", "Watchdog 6s timeout for \(videoId); retrying via watch page")
                self.navigateToWatchPage(videoId: videoId)
                self.startWatchdog(for: videoId)
            } else {
                AppDiagnosticsLog.shared.log("WebAudio", "Watchdog failed after retry for \(videoId)")
                self.shouldBePlaying = false
                self.onError?("Playback failed to start")
            }
        }
    }

    private func updateWebMediaMetadata(title: String, artist: String, artworkUrl: String) {
        let js = "window.__kanyon && window.__kanyon.setMetadata(\(Self.jsStringLiteral(title)), \(Self.jsStringLiteral(artist)), \(Self.jsStringLiteral(artworkUrl)));"
        evaluateVoid(js)
    }

    private func evaluateVoid(_ js: String) {
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    @objc private func handleDidEnterBackground() {
        guard shouldBePlaying else { return }
        backgroundResumeTask?.cancel()
        backgroundResumeTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled, let self, self.shouldBePlaying else { return }
            AppDiagnosticsLog.shared.log("WebAudio", "Background resume guard firing")
            self.evaluateVoid("window.__kanyon && window.__kanyon.resumeIfPaused();")
        }
    }

    // MARK: - WKNavigationDelegate

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let currentURL = webView.url?.absoluteString ?? ""
        AppDiagnosticsLog.shared.log("WebAudio", "didFinish: \(currentURL)")
        guard pendingWatchAutoPlay, shouldBePlaying, !currentVideoId.isEmpty else { return }
        pendingWatchAutoPlay = false

        let js = """
        window.__kanyon && window.__kanyon.ensureWatchPlayback(
            \(Self.jsStringLiteral(currentTitle)),
            \(Self.jsStringLiteral(currentArtist)),
            \(Self.jsStringLiteral(currentArtworkUrl))
        );
        """
        evaluateVoid(js)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        AppDiagnosticsLog.shared.log("WebAudio", "didFail: \(error.localizedDescription)")
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let nsErr = error as NSError
        guard nsErr.code != NSURLErrorCancelled else { return }
        AppDiagnosticsLog.shared.log("WebAudio", "didFailProvisional: \(error.localizedDescription)")
        if shouldBePlaying && !currentVideoId.isEmpty {
            onError?("Network error loading player")
        }
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
        if let url = navigationAction.request.url, let scheme = url.scheme?.lowercased(),
           scheme != "http" && scheme != "https" && scheme != "about" && scheme != "blob" && scheme != "data" {
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    // MARK: - WKScriptMessageHandler

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == Self.handlerName,
              let body = message.body as? [String: Any] else { return }

        let type = (body["type"] as? String) ?? "tick"
        let rawState = (body["state"] as? NSNumber)?.intValue ?? -1
        let state = PlayerState(rawValue: rawState) ?? .unstarted
        let currentTime = (body["currentTime"] as? NSNumber)?.doubleValue ?? 0
        let duration = (body["duration"] as? NSNumber)?.doubleValue ?? 0
        let errorCode = (body["errorCode"] as? NSNumber)?.intValue ?? 0
        let msgVideoId = (body["videoId"] as? String) ?? ""

        if currentTime.isFinite && duration.isFinite && duration >= 0 {
            onTimeUpdate?(max(0, currentTime), duration)
        }

        switch type {
        case "ready":
            if pendingWatchAutoPlay && shouldBePlaying && !currentVideoId.isEmpty {
                pendingWatchAutoPlay = false
                evaluateVoid("""
                window.__kanyon && window.__kanyon.ensureWatchPlayback(
                    \(Self.jsStringLiteral(currentTitle)),
                    \(Self.jsStringLiteral(currentArtist)),
                    \(Self.jsStringLiteral(currentArtworkUrl))
                );
                """)
            }

        case "error":
            AppDiagnosticsLog.shared.log("WebAudio", "Player error code=\(errorCode) video=\(msgVideoId.isEmpty ? currentVideoId : msgVideoId)")
            guard shouldBePlaying, !currentVideoId.isEmpty else { return }
            if !hasRetriedWatch {
                hasRetriedWatch = true
                AppDiagnosticsLog.shared.log("WebAudio", "Retrying once via watch page after error \(errorCode)")
                navigateToWatchPage(videoId: currentVideoId)
                startWatchdog(for: currentVideoId)
            } else {
                watchdogTask?.cancel()
                shouldBePlaying = false
                onError?("Playback error (code \(errorCode))")
            }

        case "ended":
            guard !currentVideoId.isEmpty, endedDispatchedForVideoId != currentVideoId else { return }
            endedDispatchedForVideoId = currentVideoId
            watchdogTask?.cancel()
            lastReportedState = .ended
            onStateChange?(.ended)
            onTrackEnded?()

        default:
            if state == .playing || state == .buffering {
                hasEnteredActiveState = true
            }
            if state == .playing {
                endedDispatchedForVideoId = ""
            }
            if state == .playing && !loggedFirstPlaying, let start = tapStartTime {
                loggedFirstPlaying = true
                watchdogTask?.cancel()
                let ms = Int(Date().timeIntervalSince(start) * 1000)
                AppDiagnosticsLog.shared.log("WebAudio", "PLAYING \(currentVideoId) in \(ms)ms (state=\(state.rawValue))")
                tapStartTime = nil
            }
            if state == .ended && !currentVideoId.isEmpty && endedDispatchedForVideoId != currentVideoId {
                endedDispatchedForVideoId = currentVideoId
                watchdogTask?.cancel()
                lastReportedState = .ended
                onStateChange?(.ended)
                onTrackEnded?()
                return
            }
            if state != lastReportedState || type == "state" {
                lastReportedState = state
                onStateChange?(state)
            }
        }
    }

    // MARK: - Utilities

    private static func jsStringLiteral(_ value: String) -> String {
        guard let data = try? JSONEncoder().encode(value),
              let encoded = String(data: data, encoding: .utf8) else {
            return "\"\""
        }
        return encoded
    }

    // MARK: - Injected Bootstrap Script (atDocumentStart)

    private static let bootstrapScript = #"""
    (function() {
        'use strict';
        if (window.__kanyonInstalled) return;
        window.__kanyonInstalled = true;

        // 1. Background playback keep-alive: pretend page is always visible.
        try {
            Object.defineProperty(document, 'hidden', { get: function() { return false; }, configurable: true });
            Object.defineProperty(document, 'visibilityState', { get: function() { return 'visible'; }, configurable: true });
            Object.defineProperty(document, 'webkitHidden', { get: function() { return false; }, configurable: true });
            Object.defineProperty(document, 'webkitVisibilityState', { get: function() { return 'visible'; }, configurable: true });
        } catch (e) {}

        var blockedEvents = {
            visibilitychange: true,
            webkitvisibilitychange: true,
            pagehide: true
        };

        try {
            var origAddEventListener = EventTarget.prototype.addEventListener;
            EventTarget.prototype.addEventListener = function(type, listener, options) {
                if (typeof type === 'string' && blockedEvents[type]) {
                    return;
                }
                return origAddEventListener.call(this, type, listener, options);
            };
            Object.keys(blockedEvents).forEach(function(evtName) {
                origAddEventListener.call(document, evtName, function(e) {
                    e.stopImmediatePropagation();
                }, true);
                origAddEventListener.call(window, evtName, function(e) {
                    e.stopImmediatePropagation();
                }, true);
            });
        } catch (e) {}

        // 2. Ad stripping in /youtubei/v1/player fetch & JSON.parse payloads.
        var adKeys = ['adPlacements', 'playerAds', 'adSlots', 'adBreakHeartbeatParams'];
        function stripAds(obj) {
            if (!obj || typeof obj !== 'object') return obj;
            for (var i = 0; i < adKeys.length; i++) {
                if (adKeys[i] in obj) {
                    try { delete obj[adKeys[i]]; } catch (e) {}
                }
            }
            return obj;
        }

        try {
            var origParse = JSON.parse;
            JSON.parse = function(text, reviver) {
                var parsed = origParse.call(this, text, reviver);
                if (parsed && typeof parsed === 'object' && !Array.isArray(parsed)) {
                    stripAds(parsed);
                }
                return parsed;
            };
        } catch (e) {}

        try {
            if (typeof window.fetch === 'function') {
                var origFetch = window.fetch;
                window.fetch = function(input, init) {
                    var url = '';
                    if (typeof input === 'string') {
                        url = input;
                    } else if (input && typeof input.url === 'string') {
                        url = input.url;
                    }
                    var promise = origFetch.apply(this, arguments);
                    if (url.indexOf('/youtubei/v1/player') === -1) {
                        return promise;
                    }
                    return promise.then(function(response) {
                        try {
                            var cloned = response.clone();
                            return cloned.text().then(function(text) {
                                try {
                                    var data = origParse(text);
                                    stripAds(data);
                                    var headers = new Headers(response.headers);
                                    headers.delete('content-length');
                                    headers.delete('content-encoding');
                                    return new Response(JSON.stringify(data), {
                                        status: response.status,
                                        statusText: response.statusText,
                                        headers: headers
                                    });
                                } catch (e) {
                                    return response;
                                }
                            });
                        } catch (e) {
                            return response;
                        }
                    });
                };
            }
        } catch (e) {}

        // 3. Bridge, metadata, and audio-first quality tuning.
        var lastState = -1;
        var lastErrorCode = 0;
        var hookedPlayer = null;
        var mutedByAd = false;

        function post(payload) {
            try {
                if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.kanyonAudio) {
                    window.webkit.messageHandlers.kanyonAudio.postMessage(payload);
                }
            } catch (e) {}
        }

        function getPlayer() {
            return document.getElementById('movie_player') || document.querySelector('.html5-video-player');
        }

        function getVideo() {
            var p = getPlayer();
            if (p) {
                var v = p.querySelector('video');
                if (v) return v;
            }
            return document.querySelector('video');
        }

        function getCurrentVideoId(p) {
            try {
                if (p && typeof p.getVideoData === 'function') {
                    var data = p.getVideoData();
                    if (data && data.video_id) return String(data.video_id);
                }
            } catch (e) {}
            return '';
        }

        function tuneQuality(p) {
            try {
                if (p && typeof p.setPlaybackQualityRange === 'function') {
                    p.setPlaybackQualityRange('tiny', 'small');
                }
                if (p && typeof p.setPlaybackQuality === 'function') {
                    p.setPlaybackQuality('tiny');
                }
            } catch (e) {}
        }

        function setMetadata(title, artist, artworkUrl) {
            try {
                if (typeof navigator !== 'undefined' && navigator.mediaSession && typeof MediaMetadata !== 'undefined') {
                    var artwork = [];
                    if (artworkUrl) {
                        artwork.push({ src: artworkUrl, sizes: '512x512', type: 'image/jpeg' });
                    }
                    navigator.mediaSession.metadata = new MediaMetadata({
                        title: title || '',
                        artist: artist || '',
                        artwork: artwork
                    });
                }
            } catch (e) {}
        }

        function readSnapshot() {
            var p = getPlayer();
            var v = getVideo();
            var state = lastState;
            var currentTime = 0;
            var duration = 0;
            var videoId = getCurrentVideoId(p);

            if (p && typeof p.getPlayerState === 'function') {
                try { state = p.getPlayerState(); } catch (e) {}
            } else if (v) {
                if (v.ended) state = 0;
                else if (v.paused) state = 2;
                else if (v.readyState < 3) state = 3;
                else state = 1;
            }

            if (p && typeof p.getCurrentTime === 'function') {
                try { currentTime = Number(p.getCurrentTime()) || 0; } catch (e) {}
            } else if (v) {
                currentTime = Number(v.currentTime) || 0;
            }

            if (p && typeof p.getDuration === 'function') {
                try { duration = Number(p.getDuration()) || 0; } catch (e) {}
            } else if (v && isFinite(v.duration)) {
                duration = Number(v.duration) || 0;
            }

            return {
                state: state,
                currentTime: isFinite(currentTime) ? currentTime : 0,
                duration: isFinite(duration) ? duration : 0,
                errorCode: lastErrorCode,
                videoId: videoId
            };
        }

        function sendEvent(type, extraState, extraError) {
            var snap = readSnapshot();
            if (typeof extraState === 'number') snap.state = extraState;
            if (typeof extraError === 'number') snap.errorCode = extraError;
            snap.type = type;
            post(snap);
        }

        function hookPlayerIfNeeded() {
            var p = getPlayer();
            if (!p || hookedPlayer === p) return;
            hookedPlayer = p;
            tuneQuality(p);

            if (typeof p.addEventListener === 'function') {
                try {
                    p.addEventListener('onStateChange', function(st) {
                        var s = Number(st);
                        lastState = isNaN(s) ? lastState : s;
                        if (s === 1 || s === 3) {
                            lastErrorCode = 0;
                            tuneQuality(p);
                        }
                        if (s === 0) {
                            sendEvent('ended', 0, 0);
                        } else {
                            sendEvent('state', lastState, 0);
                        }
                    });
                } catch (e) {}

                try {
                    p.addEventListener('onError', function(code) {
                        var c = Number(code) || 0;
                        lastErrorCode = c;
                        sendEvent('error', -1, c);
                    });
                } catch (e) {}
            }

            if (typeof p.loadVideoById === 'function') {
                sendEvent('ready');
            }
        }

        // 400ms ad-skipping safety loop.
        setInterval(function() {
            hookPlayerIfNeeded();
            var p = getPlayer();
            var v = getVideo();
            if (!p || !v) return;

            var adShowing = p.classList && (p.classList.contains('ad-showing') || p.classList.contains('ad-interrupting'));
            if (adShowing) {
                try {
                    if (!v.muted) {
                        v.muted = true;
                        mutedByAd = true;
                    }
                    if (isFinite(v.duration) && v.duration > 0) {
                        v.currentTime = v.duration;
                    }
                    var skipBtn = document.querySelector('.ytp-ad-skip-button, .ytp-ad-skip-button-modern, .ytp-skip-ad-button');
                    if (skipBtn && typeof skipBtn.click === 'function') {
                        skipBtn.click();
                    }
                } catch (e) {}
            } else if (mutedByAd) {
                try {
                    v.muted = false;
                    mutedByAd = false;
                } catch (e) {}
            }
        }, 400);

        // 500ms telemetry tick back to native SwiftUI.
        setInterval(function() {
            hookPlayerIfNeeded();
            var snap = readSnapshot();
            if (snap.state !== lastState) {
                lastState = snap.state;
                if (snap.state === 0) {
                    sendEvent('ended', 0, 0);
                } else {
                    sendEvent('state', snap.state, snap.errorCode);
                }
            } else {
                sendEvent('tick', snap.state, snap.errorCode);
            }
        }, 500);

        window.__kanyon = {
            isReady: function() {
                var p = getPlayer();
                return !!(p && typeof p.loadVideoById === 'function');
            },
            loadAndPlay: function(videoId, title, artist, artworkUrl) {
                setMetadata(title, artist, artworkUrl);
                var p = getPlayer();
                if (!p || typeof p.loadVideoById !== 'function') {
                    return 'not_ready';
                }
                hookPlayerIfNeeded();
                lastErrorCode = 0;
                mutedByAd = false;
                tuneQuality(p);
                try { if (typeof p.unMute === 'function') p.unMute(); } catch (e) {}
                try { if (typeof p.setVolume === 'function') p.setVolume(100); } catch (e) {}
                p.loadVideoById({ videoId: videoId, startSeconds: 0 });
                if (typeof p.playVideo === 'function') {
                    p.playVideo();
                }
                return 'loaded_direct';
            },
            ensureWatchPlayback: function(title, artist, artworkUrl) {
                setMetadata(title, artist, artworkUrl);
                var tries = 0;
                var timer = setInterval(function() {
                    tries += 1;
                    hookPlayerIfNeeded();
                    var p = getPlayer();
                    var v = getVideo();
                    if (p) {
                        tuneQuality(p);
                        try { if (typeof p.unMute === 'function') p.unMute(); } catch (e) {}
                        try { if (typeof p.setVolume === 'function') p.setVolume(100); } catch (e) {}
                        try {
                            if (typeof p.playVideo === 'function') p.playVideo();
                        } catch (e) {}
                    }
                    if (v) {
                        try {
                            v.muted = false;
                            var playPromise = v.play();
                            if (playPromise && typeof playPromise.catch === 'function') {
                                playPromise.catch(function() {});
                            }
                        } catch (e) {}
                    }
                    if ((p && typeof p.getPlayerState === 'function' && p.getPlayerState() === 1) || tries >= 12) {
                        clearInterval(timer);
                    }
                }, 400);
            },
            play: function() {
                var p = getPlayer();
                var v = getVideo();
                if (p) {
                    tuneQuality(p);
                    try { if (typeof p.unMute === 'function') p.unMute(); } catch (e) {}
                    try { if (typeof p.playVideo === 'function') p.playVideo(); } catch (e) {}
                }
                if (v) {
                    try {
                        v.muted = false;
                        var pr = v.play();
                        if (pr && typeof pr.catch === 'function') pr.catch(function() {});
                    } catch (e) {}
                }
            },
            pause: function() {
                var p = getPlayer();
                var v = getVideo();
                if (p && typeof p.pauseVideo === 'function') {
                    try { p.pauseVideo(); } catch (e) {}
                }
                if (v) {
                    try { v.pause(); } catch (e) {}
                }
            },
            seek: function(seconds) {
                var p = getPlayer();
                var v = getVideo();
                if (p && typeof p.seekTo === 'function') {
                    try { p.seekTo(seconds, true); return; } catch (e) {}
                }
                if (v) {
                    try { v.currentTime = seconds; } catch (e) {}
                }
            },
            resumeIfPaused: function() {
                var p = getPlayer();
                var v = getVideo();
                var state = -1;
                if (p && typeof p.getPlayerState === 'function') {
                    try { state = p.getPlayerState(); } catch (e) {}
                }
                if (state !== 1) {
                    if (p && typeof p.playVideo === 'function') {
                        try { p.playVideo(); } catch (e) {}
                    }
                    if (v && v.paused) {
                        try {
                            var pr = v.play();
                            if (pr && typeof pr.catch === 'function') pr.catch(function() {});
                        } catch (e) {}
                    }
                }
            },
            setMetadata: setMetadata
        };
    })();
    """#
}
