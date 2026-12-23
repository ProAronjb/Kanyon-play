import SwiftUI

struct ProfileView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            ZStack(alignment: .top) {
                LinearGradient(
                    colors: [
                        Color(red: 0x2F / 255.0, green: 0x4E / 255.0, blue: 0x72 / 255.0),
                        KanyonPalette.darkBackground,
                        KanyonPalette.darkBackground,
                    ],
                    startPoint: .top,
                    endPoint: .center
                )
                .ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        HStack(spacing: 18) {
                            UserAvatarBadge(account: state.account, size: 88)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(state.account?.name ?? "YouTube Music")
                                    .font(.title2.bold())
                                    .foregroundColor(.white)
                                Text("\(state.userPlaylists.count) playlists · \(state.likedSongs.count) liked songs")
                                    .font(.caption)
                                    .foregroundColor(Color(white: 0.78))
                                Text("\(state.followedArtists.count) following")
                                    .font(.caption)
                                    .foregroundColor(Color(white: 0.78))
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 16)

                        if state.likedSongs.isEmpty && state.userPlaylists.isEmpty {
                            VStack(spacing: 8) {
                                Text("No recent activity.")
                                    .font(.headline)
                                    .foregroundColor(.white)
                                Text("Check out some new music now")
                                    .font(.subheadline)
                                    .foregroundColor(Color(white: 0.7))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.top, 60)
                        } else {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("Playlists")
                                    .font(.headline)
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 20)

                                ForEach(state.userPlaylists) { pl in
                                    Button {
                                        dismiss()
                                        state.openPlaylist(pl)
                                    } label: {
                                        HStack(spacing: 12) {
                                            CachedAsyncImage(urlString: pl.thumbnailUrl, contentMode: .fill)
                                                .frame(width: 52, height: 52)
                                                .cornerRadius(4)
                                                .clipped()
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(pl.title)
                                                    .font(.subheadline.weight(.semibold))
                                                    .foregroundColor(.white)
                                                    .lineLimit(1)
                                                Text(pl.author)
                                                    .font(.caption)
                                                    .foregroundColor(Color(white: 0.7))
                                            }
                                            Spacer()
                                        }
                                        .padding(.horizontal, 20)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(.bottom, 32)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left")
                            .foregroundColor(.white)
                    }
                }
            }
        }
        .navigationViewStyle(.stack)
        .preferredColorScheme(.dark)
    }
}
