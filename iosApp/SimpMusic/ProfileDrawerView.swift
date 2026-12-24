import SwiftUI

struct ProfileDrawerView: View {
    @EnvironmentObject private var state: AppState
    let onClose: () -> Void

    var body: some View {
        ZStack(alignment: .leading) {
            Color.black.opacity(0.6)
                .ignoresSafeArea()
                .onTapGesture { onClose() }

            GeometryReader { geo in
                VStack(alignment: .leading, spacing: 0) {
                    // Header: avatar, name, View profile
                    Button {
                        onClose()
                        state.showProfileView = true
                    } label: {
                        HStack(spacing: 12) {
                            UserAvatarBadge(account: state.account, size: 46)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(state.account?.name ?? "YouTube Music")
                                    .font(.headline.bold())
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                Text("View profile")
                                    .font(.caption)
                                    .foregroundColor(Color(white: 0.68))
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 18)
                        .padding(.top, 20)
                        .padding(.bottom, 16)
                    }
                    .buttonStyle(.plain)

                    Divider().background(Color(white: 0.2))

                    VStack(alignment: .leading, spacing: 4) {
                        drawerRow(icon: "bolt", title: "What's new") {
                            onClose()
                            state.selectedTab = .home
                            state.loadHome()
                        }
                        drawerRow(icon: "clock.arrow.circlepath", title: "Recents") {
                            onClose()
                            state.openLikedSongs()
                        }
                        drawerRow(icon: "person.2", title: "Switch account") {
                            state.openAccountPicker()
                        }
                        drawerRow(icon: "gearshape", title: "Settings and privacy") {
                            onClose()
                            state.showSettings = true
                        }
                    }
                    .padding(.top, 12)

                    Spacer()
                }
                .frame(width: geo.size.width * 0.82, alignment: .leading)
                .frame(maxHeight: .infinity)
                .background(Color(red: 0x1F / 255.0, green: 0x1F / 255.0, blue: 0x1F / 255.0).ignoresSafeArea())
            }
        }
    }

    private func drawerRow(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: icon)
                    .font(.system(size: 20))
                    .foregroundColor(.white)
                    .frame(width: 26)
                Text(title)
                    .font(.body)
                    .foregroundColor(.white)
                Spacer()
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
