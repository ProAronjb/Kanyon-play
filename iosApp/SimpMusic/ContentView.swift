import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                switch state.selectedTab {
                case .home:
                    HomeView()
                case .search:
                    SearchView()
                case .library:
                    LibraryView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            MiniPlayerView()

            SolidBottomBar(selectedTab: $state.selectedTab)
        }
        .background(KanyonPalette.background(scheme).ignoresSafeArea())
        .sheet(isPresented: $state.showNowPlaying) {
            NowPlayingSheet()
                .environmentObject(state)
                .preferredColorScheme(state.themeMode.colorScheme)
        }
        .sheet(isPresented: $state.showSettings) {
            SettingsSheet()
                .environmentObject(state)
                .preferredColorScheme(state.themeMode.colorScheme)
        }
    }
}

private struct SolidBottomBar: View {
    @Binding var selectedTab: KanyonTab
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 0) {
            Divider()
                .background(KanyonPalette.divider(scheme))

            HStack(spacing: 0) {
                tabButton(.home, title: "Home", icon: "house.fill", inactiveIcon: "house")
                tabButton(.search, title: "Search", icon: "magnifyingglass", inactiveIcon: "magnifyingglass")
                tabButton(.library, title: "Library", icon: "books.vertical.fill", inactiveIcon: "books.vertical")
            }
            .padding(.top, 8)
            .padding(.bottom, 6)
            .background(KanyonPalette.background(scheme).ignoresSafeArea(edges: .bottom))
        }
    }

    private func tabButton(_ tab: KanyonTab, title: String, icon: String, inactiveIcon: String) -> some View {
        let isActive = selectedTab == tab
        return Button {
            // Instant tab switch (zero crossfade/animation overhead).
            selectedTab = tab
        } label: {
            VStack(spacing: 4) {
                Image(systemName: isActive ? icon : inactiveIcon)
                    .font(.system(size: 20, weight: isActive ? .semibold : .regular))
                Text(title)
                    .font(.caption2.weight(isActive ? .semibold : .regular))
            }
            .foregroundColor(isActive ? KanyonPalette.primaryText(scheme) : KanyonPalette.secondaryText(scheme))
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
