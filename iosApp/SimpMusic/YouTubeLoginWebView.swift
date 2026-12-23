import SwiftUI
import WebKit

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
                            onLoggedIn(cleaned)
                            showPasteCookie = false
                            dismiss()
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color.primary)
                        .foregroundColor(Color(UIColor.systemBackground))
                        .cornerRadius(8)
                        Spacer()
                    }
                    .padding()
                    .navigationTitle("Paste Cookie")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .navigationBarLeading) {
                            Button("Cancel") { showPasteCookie = false }
                        }
                    }
                }
                .navigationViewStyle(.stack)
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
            // Allow navigation inside the WebView without bouncing to external YouTube app.
            decisionHandler(WKNavigationActionPolicy(rawValue: WKNavigationActionPolicy.allow.rawValue + 2) ?? .allow)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard !captured else { return }
            webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { [weak self] cookies in
                guard let self, !self.captured else { return }
                let ytCookies = cookies.filter {
                    $0.domain.contains("youtube.com") || $0.domain.contains("google.com")
                }
                let names = Set(ytCookies.map { $0.name })
                let hasAuth = names.contains("SAPISID") || names.contains("__Secure-3PAPISID") || names.contains("SID")
                if hasAuth {
                    self.captured = true
                    let header = ytCookies.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
                    DispatchQueue.main.async {
                        self.onCookieCaptured(header)
                    }
                }
            }
        }
    }
}
