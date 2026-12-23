import SwiftUI
import WebKit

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

                Image(systemName: "waveform.circle.fill")
                    .font(.system(size: 72))
                    .foregroundColor(Color(red: 0x1E / 255.0, green: 0xD7 / 255.0, blue: 0x60 / 255.0))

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
            YouTubeLoginSheet(onLoggedIn: onLoggedIn)
        }
        .sheet(isPresented: $showPasteCookie) {
            PasteCookieSheet(pastedCookie: $pastedCookie) { cookie in
                onLoggedIn(cookie)
            }
        }
    }
}

struct YouTubeLoginSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onLoggedIn: (String) -> Void
    @State private var showPasteCookie = false
    @State private var pastedCookie = ""

    var body: some View {
        NavigationView {
            YouTubeWebViewRepresentable { cookieHeader in
                onLoggedIn(cookieHeader)
                dismiss()
            }
            .navigationTitle("YouTube Music Sign In")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Paste Cookie") { showPasteCookie = true }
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

        if let url = URL(string: "https://accounts.google.com/ServiceLogin?service=youtube&continue=https%3A%2F%2Fmusic.youtube.com%2F") {
            webView.load(URLRequest(url: url))
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate {
        private let onCookieCaptured: (String) -> Void
        private var captured = false

        init(onCookieCaptured: @escaping (String) -> Void) {
            self.onCookieCaptured = onCookieCaptured
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
            decisionHandler(WKNavigationActionPolicy(rawValue: WKNavigationActionPolicy.allow.rawValue + 2) ?? .allow)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard !captured else { return }
            webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { [weak self] cookies in
                guard let self else { return }
                let ytCookies = cookies.filter {
                    $0.domain.contains("youtube.com") || $0.domain.contains("google.com")
                }
                let names = Set(ytCookies.map { $0.name })
                let hasAuth = names.contains("SAPISID") || names.contains("__Secure-3PAPISID") || names.contains("SID")
                guard hasAuth else { return }
                let header = ytCookies.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
                Task { @MainActor [weak self] in
                    guard let self, !self.captured else { return }
                    self.captured = true
                    self.onCookieCaptured(header)
                }
            }
        }
    }
}
