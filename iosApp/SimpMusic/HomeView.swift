import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        NavigationView {
            ZStack {
                KanyonPalette.background(scheme).ignoresSafeArea()

                if state.isLoadingHome && state.homeSections.isEmpty {
                    ProgressView()
                        .tint(KanyonPalette.primaryText(scheme))
                } else if let error = state.homeError, state.homeSections.isEmpty {
                    VStack(spacing: 12) {
                        Text(error)
                            .font(.subheadline)
                            .foregroundColor(KanyonPalette.secondaryText(scheme))
                            .multilineTextAlignment(.center)
                        Button("Retry") { state.loadHome() }
                            .foregroundColor(KanyonPalette.primaryText(scheme))
                            .padding(.horizontal, 20)
                            .padding(.vertical, 8)
                            .background(KanyonPalette.surface(scheme))
                            .cornerRadius(8)
                    }
                    .padding()
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 24) {
                            ForEach(state.homeSections) { section in
                                VStack(alignment: .leading, spacing: 12) {
                                    Text(section.title)
                                        .font(.title3.bold())
                                        .foregroundColor(KanyonPalette.primaryText(scheme))
                                        .padding(.horizontal, 16)

                                    ScrollView(.horizontal, showsIndicators: false) {
                                        LazyHStack(alignment: .top, spacing: 12) {
                                            ForEach(section.tracks) { track in
                                                Button {
                                                    state.playTrack(track, in: section.tracks)
                                                } label: {
                                                    VStack(alignment: .leading, spacing: 6) {
                                                        TrackArtworkView(urlString: track.thumbnailUrl, isVideo: track.isVideo)
                                                            .frame(width: track.isVideo ? 208 : 136, height: track.isVideo ? 117 : 136)
                                                            .background(KanyonPalette.surface(scheme))
                                                            .cornerRadius(6)
                                                            .clipped()

                                                        Text(track.title)
                                                            .font(.subheadline.weight(.semibold))
                                                            .foregroundColor(KanyonPalette.primaryText(scheme))
                                                            .lineLimit(1)

                                                        Text(track.artist)
                                                            .font(.caption)
                                                            .foregroundColor(KanyonPalette.secondaryText(scheme))
                                                            .lineLimit(1)
                                                    }
                                                    .frame(width: track.isVideo ? 208 : 136, alignment: .leading)
                                                }
                                                .buttonStyle(.plain)
                                            }
                                        }
                                        .padding(.horizontal, 16)
                                    }
                                }
                            }
                        }
                        .padding(.top, 12)
                        .padding(.bottom, 12)
                    }
                }
            }
            .navigationTitle("Kanyon Play")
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
            if state.homeSections.isEmpty && !state.isLoadingHome {
                state.loadHome()
            }
        }
    }
}

struct TrackArtworkView: View {
    let urlString: String
    let isVideo: Bool

    var body: some View {
        if let url = URL(string: urlString), !urlString.isEmpty {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    if isVideo {
                        image
                            .resizable()
                            .scaledToFit()
                    } else {
                        image
                            .resizable()
                            .scaledToFill()
                    }
                default:
                    Image(systemName: "music.note")
                        .foregroundColor(.gray)
                }
            }
        } else {
            Image(systemName: "music.note")
                .foregroundColor(.gray)
        }
    }
}
