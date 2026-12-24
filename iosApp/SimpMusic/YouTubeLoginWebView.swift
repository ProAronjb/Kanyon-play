import SwiftUI
import WebKit

enum YouTubeWebMode: Sendable {
    case switchAccount
    case addAccount
}

struct AuthGateView: View {
    let onLoggedIn: (String) -> Void
    @State private var showWebView = false
    @State private var showPasteCookie = false
    @State private var pastedCookie = ""

    var body: some View {
        ZStack {
            Color(red: 0x12 / 255.0, green: 0x12 / 255.0, blue: 0x12 / 255.0).ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer()

                Image("KanyonLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 96, height: 96)
                    .cornerRadius(22)

                VStack(spacing: 8) {
                    Text("Kanyon Play")
                        .font(.largeTitle.bold())
                        .foregroundColor(.white)
                    Text("Sign in with YouTube Music to sync your playlists, liked songs, and listening history.")
                        .font(.subheadline)
                        .foregroundColor(Color(red: 0xB3 / 255.0, green: 0xB3 / 255.0, blue: 0xB3 / 255.0))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)
                }

                Spacer()

                VStack(spacing: 12) {
                    Button {
                        showWebView = true
                    } label: {
                        Text("Sign in to YouTube Music")
                            .font(.headline)
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Color(red: 0x1E / 255.0, green: 0xD7 / 255.0, blue: 0x60 / 255.0))
                            .cornerRadius(28)
                    }

                    Button {
                        showPasteCookie = true
                    } label: {
                        Text("Paste Cookie")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color(red: 0x28 / 255.0, green: 0x28 / 255.0, blue: 0x28 / 255.0))
                            .cornerRadius(28)
                    }
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 36)
            }
        }
        .sheet(isPresented: $showWebView) {
            YouTubeLoginSheet(mode: .addAccount, onLoggedIn: onLoggedIn)
        }
        .sheet(isPresented: $showPasteCookie) {
            PasteCookieSheet(pastedCookie: $pastedCookie) { cookie in
                onLoggedIn(cookie)
            }
        }
    }
}

struct YouTubeLoginSheet: View {
    var mode: YouTubeWebMode = .switchAccount
    @Environment(\.dismiss) private var dismiss
    let onLoggedIn: (String) -> Void
    @State private var showPasteCookie = false
    @State private var pastedCookie = ""
    @State private var captureTrigger = 0

    var body: some View {
        NavigationView {
            YouTubeWebViewRepresentable(
                mode: mode,
                captureTrigger: captureTrigger
            ) { cookieHeader in
                onLoggedIn(cookieHeader)
                dismiss()
            }
            .navigationTitle(mode == .addAccount ? "Sign In" : "Switch Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 12) {
                        Button("Use This Account") {
                            captureTrigger += 1
                        }
                        .font(.subheadline.bold())
                        .foregroundColor(Color(red: 0x1E / 255.0, green: 0xD7 / 255.0, blue: 0x60 / 255.0))

                        Button {
                            showPasteCookie = true
                        } label: {
                            Image(systemName: "doc.on.clipboard")
                        }
                    }
                }
            }
            .sheet(isPresented: $showPasteCookie) {
                PasteCookieSheet(pastedCookie: $pastedCookie) { cookie in
                    onLoggedIn(cookie)
                    dismiss()
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}

private struct PasteCookieSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var pastedCookie: String
    let onSave: (String) -> Void

    var body: some View {
        NavigationView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Paste your YouTube Music cookie header:")
                    .font(.subheadline)
                TextEditor(text: $pastedCookie)
                    .font(.system(.caption, design: .monospaced))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.gray.opacity(0.4)))
                Button("Save Cookie") {
                    let cleaned = pastedCookie.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !cleaned.isEmpty else { return }
                    onSave(cleaned)
                    dismiss()
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color(red: 0x1E / 255.0, green: 0xD7 / 255.0, blue: 0x60 / 255.0))
                .foregroundColor(.black)
                .font(.headline)
                .cornerRadius(24)
                Spacer()
            }
            .padding()
            .navigationTitle("Paste Cookie")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}

private struct YouTubeWebViewRepresentable: UIViewRepresentable {
    let mode: YouTubeWebMode
    let captureTrigger: Int
    let onCookieCaptured: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onCookieCaptured: onCookieCaptured)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.defaultWebpagePreferences.allowsContentJavaScript = true

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 15_8_8 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/15.8 Mobile/15E148 Safari/604.1"
        webView.navigationDelegate = context.coordinator
        context.coordinator.webView = webView

        let urlString: String
        if mode == .addAccount {
            // Force Google AddSession screen so existing cookies never auto-close the WebView.
            urlString = "https://accounts.google.com/AddSession?service=youtube&continue=https%3A%2F%2Fmusic.youtube.com%2F"
        } else {
            urlString = "https://accounts.google.com/AccountChooser?service=youtube&continue=https%3A%2F%2Fmusic.youtube.com%2F"
        }
        if let url = URL(string: urlString) {
            webView.load(URLRequest(url: url))
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        if captureTrigger != context.coordinator.lastTrigger {
            context.coordinator.lastTrigger = captureTrigger
            context.coordinator.captureCurrentSession()
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        private let onCookieCaptured: (String) -> Void
        weak var webView: WKWebView?
        var lastTrigger = 0

        init(onCookieCaptured: @escaping (String) -> Void) {
            self.onCookieCaptured = onCookieCaptured
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
            decisionHandler(WKNavigationActionPolicy(rawValue: WKNavigationActionPolicy.allow.rawValue + 2) ?? .allow)
        }

        func captureCurrentSession() {
            guard let webView else { return }
            webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { [weak self] cookies in
                guard let self else { return }
                let ytCookies = cookies.filter {
                    $0.domain.contains("youtube.com") || $0.domain.contains("google.com")
                }
                let header = ytCookies.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
                let js = "window.ytcfg && window.ytcfg.get ? JSON.stringify({ pageId: window.ytcfg.get('DELEGATED_SESSION_ID') || '', dataSyncId: window.ytcfg.get('DATASYNC_ID') || '', authUser: String(window.ytcfg.get('SESSION_INDEX') || '0'), userName: window.ytcfg.get('USER_NAME') || '' }) : '{}'"
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if let result = try? await webView.evaluateJavaScript(js) as? String,
                       let data = result.data(using: .utf8),
                       let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                        let pageId = (obj["pageId"] as? String) ?? ""
                        let dataSyncId = (obj["dataSyncId"] as? String) ?? ""
                        if !pageId.isEmpty {
                            YouTubeMusicAPI.shared.saveSelectedPageId(pageId)
                        } else if !dataSyncId.isEmpty, let first = dataSyncId.components(separatedBy: "||").first, !first.isEmpty {
                            YouTubeMusicAPI.shared.saveSelectedPageId(first)
                        }
                    }
                    self.onCookieCaptured(header)
                }
            }
        }
    }
}

struct BrandAccountPickerSheet: View {
    let accounts: [KanyonAccountItem]
    let isLoading: Bool
    let errorMessage: String?
    let onSelect: (KanyonAccountItem) -> Void
    let onRetry: () -> Void
    let onSwitchInWeb: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            ZStack {
                Color(red: 0x12 / 255.0, green: 0x12 / 255.0, blue: 0x12 / 255.0).ignoresSafeArea()

                if isLoading {
                    VStack(spacing: 12) {
                        ProgressView().tint(Color(red: 0x1E / 255.0, green: 0xD7 / 255.0, blue: 0x60 / 255.0))
                        Text("Loading accounts...")
                            .font(.subheadline)
                            .foregroundColor(Color(white: 0.7))
                    }
                } else if accounts.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: "person.2.slash")
                            .font(.largeTitle)
                            .foregroundColor(Color(white: 0.6))
                        Text(errorMessage ?? "Could not load Brand Accounts.")
                            .font(.subheadline)
                            .foregroundColor(Color(white: 0.78))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 28)

                        Button(action: onRetry) {
                            Text("Retry")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(.black)
                                .frame(width: 220)
                                .padding(.vertical, 11)
                                .background(Color(red: 0x1E / 255.0, green: 0xD7 / 255.0, blue: 0x60 / 255.0))
                                .cornerRadius(24)
                        }

                        Button(action: onSwitchInWeb) {
                            Text("Switch via YouTube Music Web")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(.white)
                                .frame(width: 240)
                                .padding(.vertical, 11)
                                .background(Color(red: 0x28 / 255.0, green: 0x28 / 255.0, blue: 0x28 / 255.0))
                                .cornerRadius(24)
                        }
                    }
                } else {
                    ScrollView {
                        VStack(spacing: 10) {
                            Text("Choose your YouTube Music account")
                                .font(.title3.bold())
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 16)
                                .padding(.top, 8)
                                .padding(.bottom, 4)

                            ForEach(accounts) { account in
                                Button {
                                    onSelect(account)
                                    dismiss()
                                } label: {
                                    HStack(spacing: 14) {
                                        CachedAsyncImage(urlString: account.avatarUrl, contentMode: .fill, placeholderIcon: "person.fill")
                                            .frame(width: 52, height: 52)
                                            .clipShape(Circle())

                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(account.name)
                                                .font(.headline)
                                                .foregroundColor(.white)
                                                .lineLimit(1)
                                            if !account.handle.isEmpty {
                                                Text(account.handle)
                                                    .font(.caption)
                                                    .foregroundColor(Color(white: 0.72))
                                                    .lineLimit(1)
                                            }
                                            if !account.subscriberText.isEmpty {
                                                Text(account.subscriberText)
                                                    .font(.caption2)
                                                    .foregroundColor(Color(white: 0.58))
                                                    .lineLimit(1)
                                            }
                                        }
                                        Spacer()
                                        if account.isSelected {
                                            Text("Signed in")
                                                .font(.caption2.bold())
                                                .foregroundColor(Color(red: 0x1E / 255.0, green: 0xD7 / 255.0, blue: 0x60 / 255.0))
                                        }
                                    }
                                    .padding(12)
                                    .background(Color(red: 0x24 / 255.0, green: 0x24 / 255.0, blue: 0x24 / 255.0))
                                    .cornerRadius(12)
                                    .padding(.horizontal, 16)
                                }
                                .buttonStyle(.plain)
                            }

                            Button(action: onSwitchInWeb) {
                                Text("Add / Switch via YouTube Music Web")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(Color(white: 0.78))
                                    .padding(.top, 12)
                            }
                        }
                        .padding(.bottom, 24)
                    }
                }
            }
            .navigationTitle("YouTube Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}
