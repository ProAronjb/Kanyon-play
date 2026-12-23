import SwiftUI

struct QueueSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            ZStack {
                KanyonPalette.darkBackground.ignoresSafeArea()

                List {
                    if let current = state.currentTrack {
                        Section("Now Playing") {
                            HStack(spacing: 12) {
                                CachedAsyncImage(urlString: current.thumbnailUrl, contentMode: .fill)
                                    .frame(width: 44, height: 44)
                                    .cornerRadius(4)
                                    .clipped()
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(current.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(KanyonPalette.spotifyGreen)
                                        .lineLimit(1)
                                    Text(current.artist)
                                        .font(.caption)
                                        .foregroundColor(Color(white: 0.7))
                                        .lineLimit(1)
                                }
                                Spacer()
                            }
                            .listRowBackground(KanyonPalette.darkSurface)
                        }
                    }

                    Section("Next Up") {
                        let upNext = state.queue.enumerated().filter { $0.offset != state.currentIndex }
                        if upNext.isEmpty {
                            Text("Queue is empty")
                                .font(.subheadline)
                                .foregroundColor(.gray)
                                .listRowBackground(KanyonPalette.darkBackground)
                        } else {
                            ForEach(upNext, id: \.element.id) { idx, track in
                                Button {
                                    state.jumpToQueueIndex(idx)
                                } label: {
                                    HStack(spacing: 12) {
                                        CachedAsyncImage(urlString: track.thumbnailUrl, contentMode: .fill)
                                            .frame(width: 42, height: 42)
                                            .cornerRadius(4)
                                            .clipped()
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(track.title)
                                                .font(.subheadline.weight(.medium))
                                                .foregroundColor(.white)
                                                .lineLimit(1)
                                            Text(track.artist)
                                                .font(.caption)
                                                .foregroundColor(Color(white: 0.7))
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                    }
                                }
                                .listRowBackground(KanyonPalette.darkBackground)
                            }
                            .onDelete { offsets in
                                let actualOffsets = IndexSet(offsets.compactMap { localIdx in
                                    upNext.indices.contains(localIdx) ? upNext[localIdx].offset : nil
                                })
                                state.removeQueueItem(at: actualOffsets)
                            }
                        }
                    }
                }
                .listStyle(.plain)
            }
            .navigationTitle("Queue")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Clear") { state.clearUpNext() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
        .preferredColorScheme(.dark)
    }
}
