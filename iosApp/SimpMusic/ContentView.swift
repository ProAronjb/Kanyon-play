import SwiftUI
import WebKit

struct ContentView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var scheme
    @State private var newPlaylistTitle = ""

    var body: some View {
        ZStack(alignment: .bottom) {
            KanyonWebAudioHostView(webView: state.webAudioEngine.webView)
                .frame(width: 1, height: 1)
                .opacity(0.01)
                .allowsHitTesting(false)

            ZStack {
                switch state.selectedTab {
                case .home:
                    HomeView()
                case .search:
                    SearchView()
                case .library:
                    LibraryView()
                }

                if let channelId = state.activeArtistId {
                    ArtistDetailView(channelId: channelId)
                        .id(channelId)
                } else if let item = state.activePlaylist {
                    PlaylistDetailView(item: item)
                        .id(item.id)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(KanyonPalette.background(scheme).ignoresSafeArea())

            VStack(spacing: 0) {
                MiniPlayerView()
                SpotifyBottomBar(
                    selectedTab: $state.selectedTab,
                    showCreatePopup: $state.showCreatePopup
                )
            }

            if state.isSyncingLibrary {
                VStack {
                    HStack(spacing: 8) {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(.black)
                            .scaleEffect(0.8)
                        Text("Syncing with YouTube Music...")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.black)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(KanyonPalette.spotifyGreen)
                    .cornerRadius(20)
                    .padding(.top, 8)
                    Spacer()
                }
                .allowsHitTesting(false)
            }

            if state.showCreatePopup {
                Color.black.opacity(0.45)
                    .ignoresSafeArea()
                    .onTapGesture { state.showCreatePopup = false }

                VStack(spacing: 0) {
                    Spacer()
                    CreatePopupCard(
                        onCreatePlaylist: {
                            state.showCreatePopup = false
                            newPlaylistTitle = ""
                            state.showCreatePlaylistDialog = true
                        },
                        onAddArtists: {
                            state.showCreatePopup = false
                            state.closeOverlays()
                            state.focusSearchForArtists = true
                            state.selectedTab = .search
                        }
                    )
                    .padding(.horizontal, 12)
                    .padding(.bottom, 68)
                }
            }
            if state.showProfileDrawer {
                ProfileDrawerView {
                    state.showProfileDrawer = false
                }
            }
        }
        .fullScreenCover(isPresented: $state.showNowPlaying) {
            NowPlayingSheet()
                .environmentObject(state)
        }
        .sheet(isPresented: $state.showProfileView) {
            ProfileView()
                .environmentObject(state)
        }
        .sheet(isPresented: $state.showQueueSheet) {
            QueueSheet()
                .environmentObject(state)
        }
        .sheet(isPresented: $state.showSettings) {
            SettingsSheet()
                .environmentObject(state)
        }
        .sheet(isPresented: $state.showAccountPicker) {
            BrandAccountPickerSheet(
                accounts: state.brandAccounts,
                isLoading: state.isLoadingAccounts,
                errorMessage: state.accountsError,
                onSelect: { selected in
                    state.switchAccount(to: selected)
                },
                onRetry: {
                    state.openAccountPicker()
                },
                onSwitchInWeb: {
                    state.showAccountPicker = false
                    state.webLoginMode = .switchAccount
                    state.showWebAccountSwitch = true
                }
            )
        }
        .sheet(isPresented: $state.showWebAccountSwitch) {
            YouTubeLoginSheet(mode: state.webLoginMode) { cookie in
                state.handleWebAccountSwitch(cookie: cookie, pageId: YouTubeMusicAPI.shared.selectedPageId)
            }
        }
        .sheet(isPresented: $state.showCreatePlaylistDialog) {
            CreatePlaylistSheet(title: $newPlaylistTitle) { name in
                state.createPlaylist(title: name) { _ in }
            }
        }
    }
}

private struct CreatePopupCard: View {
    let onCreatePlaylist: () -> Void
    let onAddArtists: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            popupRow(
                icon: "music.note",
                title: "Playlist",
                subtitle: "Create a YouTube Music playlist",
                action: onCreatePlaylist
            )
            popupRow(
                icon: "person.badge.plus",
                title: "Add artists",
                subtitle: "Search and follow artists you like",
                action: onAddArtists
            )
        }
        .padding(14)
        .background(Color(red: 0x28 / 255.0, green: 0x28 / 255.0, blue: 0x28 / 255.0))
        .cornerRadius(16)
    }

    private func popupRow(icon: String, title: String, subtitle: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 48, height: 48)
                    .background(Color(white: 0.25))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                        .foregroundColor(.white)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(Color(red: 0xB3 / 255.0, green: 0xB3 / 255.0, blue: 0xB3 / 255.0))
                }
                Spacer()
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct CreatePlaylistSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var title: String
    let onCreate: (String) -> Void

    var body: some View {
        NavigationView {
            VStack(spacing: 16) {
                Text("Give your playlist a name")
                    .font(.headline)
                TextField("Playlist name", text: $title)
                    .textFieldStyle(.roundedBorder)
                    .padding(.horizontal)
                Button {
                    let cleaned = title.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !cleaned.isEmpty else { return }
                    onCreate(cleaned)
                    dismiss()
                } label: {
                    Text("Create")
                        .font(.headline)
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(KanyonPalette.spotifyGreen)
                        .cornerRadius(24)
                }
                .padding(.horizontal)
                Spacer()
            }
            .padding(.top, 28)
            .navigationTitle("New Playlist")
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

private struct SpotifyBottomBar: View {
    @Binding var selectedTab: KanyonTab
    @Binding var showCreatePopup: Bool
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 0) {
            Divider()
                .background(KanyonPalette.divider(scheme))

            HStack(spacing: 0) {
                tabButton(.home, title: "Home", icon: "house.fill", inactiveIcon: "house")
                tabButton(.search, title: "Search", icon: "magnifyingglass", inactiveIcon: "magnifyingglass")
                tabButton(.library, title: "Your Library", icon: "books.vertical.fill", inactiveIcon: "books.vertical")
                createButton
            }
            .padding(.top, 7)
            .padding(.bottom, 6)
            .background(KanyonPalette.background(scheme).ignoresSafeArea(edges: .bottom))
        }
    }

    private func tabButton(_ tab: KanyonTab, title: String, icon: String, inactiveIcon: String) -> some View {
        let isActive = selectedTab == tab && !showCreatePopup
        return Button {
            showCreatePopup = false
            state.closeOverlays()
            selectedTab = tab
        } label: {
            VStack(spacing: 3) {
                Image(systemName: isActive ? icon : inactiveIcon)
                    .font(.system(size: 20, weight: isActive ? .semibold : .regular))
                Text(title)
                    .font(.system(size: 10, weight: isActive ? .semibold : .regular))
            }
            .foregroundColor(isActive ? KanyonPalette.primaryText(scheme) : KanyonPalette.secondaryText(scheme))
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var createButton: some View {
        Button {
            showCreatePopup.toggle()
        } label: {
            if showCreatePopup {
                ZStack {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 40, height: 40)
                    Image(systemName: "xmark")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.black)
                }
                .frame(maxWidth: .infinity)
            } else {
                VStack(spacing: 3) {
                    Image(systemName: "plus")
                        .font(.system(size: 22, weight: .regular))
                    Text("Create")
                        .font(.system(size: 10))
                }
                .foregroundColor(KanyonPalette.secondaryText(scheme))
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
    }
}

struct UserAvatarBadge: View {
    let account: KanyonAccountInfo?
    let size: CGFloat

    var body: some View {
        if let url = account?.avatarUrl, !url.isEmpty {
            CachedAsyncImage(urlString: url, contentMode: .fill, placeholderIcon: "person.fill")
                .frame(width: size, height: size)
                .clipShape(Circle())
        } else {
            ZStack {
                Circle()
                    .fill(Color(red: 0x4E / 255.0, green: 0x9B / 255.0, blue: 0xF5 / 255.0))
                Text(account?.initial ?? "A")
                    .font(.system(size: size * 0.48, weight: .bold))
                    .foregroundColor(.black)
            }
            .frame(width: size, height: size)
        }
    }
}

private struct KanyonWebAudioHostView: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView {
        webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
