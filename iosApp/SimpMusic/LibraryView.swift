import SwiftUI

struct LibraryView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        NavigationView {
            ZStack {
                KanyonPalette.background(scheme).ignoresSafeArea()

                if state.isLoadingLibrary && state.likedSongs.isEmpty {
                    ProgressView()
                        .tint(KanyonPalette.primaryText(scheme))
                } else if state.likedSongs.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "heart")
                            .font(.largeTitle)
                            .foregroundColor(KanyonPalette.secondaryText(scheme))
                        Text("No liked songs yet")
                            .font(.subheadline)
                            .foregroundColor(KanyonPalette.secondaryText(scheme))
                    }
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 8) {
                            Text("Liked Songs")
                                .font(.headline)
                                .foregroundColor(KanyonPalette.primaryText(scheme))
                                .padding(.horizontal, 16)
                                .padding(.top, 8)

                            ForEach(state.likedSongs) { track in
                                Button {
                                    state.playTrack(track, in: state.likedSongs)
                                } label: {
                                    HStack(spacing: 12) {
                                        TrackArtworkView(urlString: track.thumbnailUrl, isVideo: track.isVideo)
                                            .frame(width: track.isVideo ? 80 : 52, height: track.isVideo ? 45 : 52)
                                            .background(KanyonPalette.surface(scheme))
                                            .cornerRadius(4)
                                            .clipped()

                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(track.title)
                                                .font(.subheadline.weight(.medium))
                                                .foregroundColor(KanyonPalette.primaryText(scheme))
                                                .lineLimit(1)
                                            Text(track.artist)
                                                .font(.caption)
                                                .foregroundColor(KanyonPalette.secondaryText(scheme))
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 4)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.bottom, 12)
                    }
                }
            }
            .navigationTitle("Library")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        state.showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                            .foregroundColor(KanyonPalette.primaryText(scheme))
                    }
                }
            }
        }
        .navigationViewStyle(.stack)
        .onAppear {
            state.loadLibrary()
        }
    }
}
