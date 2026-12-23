import SwiftUI
import KanyonCore

struct SettingsSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var showYouTubeLogin = false
    @State private var showSpotifyCookie = false
    @State private var spotifyInput = ""
    @State private var showAppLog = false

    var body: some View {
        NavigationView {
            Form {
                Section("Appearance") {
                    Picker("Theme", selection: $state.themeMode) {
                        ForEach(ThemeMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                }

                Section("YouTube Music") {
                    if state.isYouTubeLoggedIn {
                        HStack {
                            Text("Status")
                            Spacer()
                            Text("Signed in").foregroundColor(.secondary)
                        }
                        Button("Sign out of YouTube Music", role: .destructive) {
                            KanyonCore.shared.logoutYouTube {
                                Task { @MainActor in
                                    state.refreshAuthState()
                                    state.loadHome()
                                }
                            }
                        }
                    } else {
                        Button("Sign in to YouTube Music") {
                            showYouTubeLogin = true
                        }
                    }
                }

                Section("Spotify") {
                    if state.isSpotifyLoggedIn {
                        HStack {
                            Text("Status")
                            Spacer()
                            Text("Connected").foregroundColor(.secondary)
                        }
                        Button("Disconnect Spotify", role: .destructive) {
                            KanyonCore.shared.logoutSpotify {
                                Task { @MainActor in
                                    state.refreshAuthState()
                                }
                            }
                        }
                    } else {
                        Button("Connect Spotify (sp_dc cookie)") {
                            showSpotifyCookie = true
                        }
                    }

                    Toggle("Enable Spotify Lyrics", isOn: Binding(
                        get: { state.spotifyLyricsEnabled },
                        set: { value in
                            state.spotifyLyricsEnabled = value
                            KanyonCore.shared.setSpotifyLyricsEnabled(enabled: value)
                        }
                    ))

                    Toggle("Enable Canvas", isOn: Binding(
                        get: { state.spotifyCanvasEnabled },
                        set: { value in
                            state.spotifyCanvasEnabled = value
                            KanyonCore.shared.setSpotifyCanvasEnabled(enabled: value)
                        }
                    ))
                }

                Section("About") {
                    HStack {
                        Text("Author")
                        Spacer()
                        Text("Aron JB").foregroundColor(.secondary)
                    }
                    Button("App log") {
                        showAppLog = true
                    }
                }

                Section {
                    VStack(spacing: 4) {
                        Text("@2026 Kanyon Play v2.8.0")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                        Text("Aron JB")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $showYouTubeLogin) {
                YouTubeLoginSheet { cookie in
                    KanyonCore.shared.saveYouTubeCookie(cookie: cookie) { _ in
                        Task { @MainActor in
                            state.refreshAuthState()
                            state.loadHome()
                        }
                    }
                }
            }
            .sheet(isPresented: $showSpotifyCookie) {
                NavigationView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Paste your Spotify sp_dc cookie:")
                            .font(.subheadline)
                        TextField("sp_dc value", text: $spotifyInput)
                            .textFieldStyle(.roundedBorder)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                        Button("Save") {
                            let val = spotifyInput.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !val.isEmpty else { return }
                            KanyonCore.shared.saveSpotifyCookie(spdc: val) { _ in
                                Task { @MainActor in
                                    state.refreshAuthState()
                                    spotifyInput = ""
                                    showSpotifyCookie = false
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color.primary)
                        .foregroundColor(Color(UIColor.systemBackground))
                        .cornerRadius(8)
                        Spacer()
                    }
                    .padding()
                    .navigationTitle("Connect Spotify")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .navigationBarLeading) {
                            Button("Cancel") { showSpotifyCookie = false }
                        }
                    }
                }
                .navigationViewStyle(.stack)
            }
            .sheet(isPresented: $showAppLog) {
                NavigationView {
                    ScrollView {
                        Text(KanyonCore.shared.getLogText())
                            .font(.system(.caption, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                    }
                    .navigationTitle("App log")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button("Close") { showAppLog = false }
                        }
                    }
                }
                .navigationViewStyle(.stack)
            }
        }
        .navigationViewStyle(.stack)
    }
}
