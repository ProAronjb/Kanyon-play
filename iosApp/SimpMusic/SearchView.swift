import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.colorScheme) private var scheme
    @State private var query = ""
    @State private var debounceTask: Task<Void, Never>?

    var body: some View {
        NavigationView {
            ZStack {
                KanyonPalette.background(scheme).ignoresSafeArea()

                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(KanyonPalette.secondaryText(scheme))
                        TextField("Songs, artists, videos", text: $query)
                            .foregroundColor(KanyonPalette.primaryText(scheme))
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .submitLabel(.search)
                            .onSubmit {
                                debounceTask?.cancel()
                                state.performSearch(query: query)
                            }
                            .onChange(of: query) { newValue in
                                debounceTask?.cancel()
                                debounceTask = Task {
                                    try? await Task.sleep(nanoseconds: 350_000_000)
                                    if !Task.isCancelled {
                                        await MainActor.run {
                                            state.performSearch(query: newValue)
                                        }
                                    }
                                }
                            }
                        if !query.isEmpty {
                            Button {
                                query = ""
                                state.performSearch(query: "")
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(KanyonPalette.secondaryText(scheme))
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(KanyonPalette.surface(scheme))
                    .cornerRadius(8)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)

                    if state.isSearching {
                        Spacer()
                        ProgressView()
                            .tint(KanyonPalette.primaryText(scheme))
                        Spacer()
                    } else if let error = state.searchError {
                        Spacer()
                        Text(error)
                            .font(.subheadline)
                            .foregroundColor(KanyonPalette.secondaryText(scheme))
                            .padding()
                        Spacer()
                    } else if state.searchSongs.isEmpty && state.searchVideos.isEmpty {
                        Spacer()
                        Text(query.isEmpty ? "Search YouTube Music" : "No results")
                            .font(.subheadline)
                            .foregroundColor(KanyonPalette.secondaryText(scheme))
                        Spacer()
                    } else {
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 16) {
                                if !state.searchSongs.isEmpty {
                                    Text("Songs")
                                        .font(.headline)
                                        .foregroundColor(KanyonPalette.primaryText(scheme))
                                        .padding(.horizontal, 16)

                                    ForEach(state.searchSongs) { track in
                                        SearchRowView(track: track) {
                                            state.playTrack(track, in: state.searchSongs)
                                        }
                                    }
                                }

                                if !state.searchVideos.isEmpty {
                                    Text("Videos")
                                        .font(.headline)
                                        .foregroundColor(KanyonPalette.primaryText(scheme))
                                        .padding(.horizontal, 16)
                                        .padding(.top, 8)

                                    ForEach(state.searchVideos) { track in
                                        SearchRowView(track: track) {
                                            state.playTrack(track, in: state.searchVideos)
                                        }
                                    }
                                }
                            }
                            .padding(.vertical, 8)
                        }
                    }
                }
            }
            .navigationTitle("Search")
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
    }
}

private struct SearchRowView: View {
    let track: KanyonTrackItem
    let onTap: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                TrackArtworkView(urlString: track.thumbnailUrl, isVideo: track.isVideo)
                    .frame(width: track.isVideo ? 96 : 52, height: track.isVideo ? 54 : 52)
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
