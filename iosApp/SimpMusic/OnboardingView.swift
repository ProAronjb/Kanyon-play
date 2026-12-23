import SwiftUI
import KanyonCore

private struct OnboardingLanguage: Identifiable, Sendable {
    let id: String
    let title: String
    let color: Color
}

struct OnboardingView: View {
    @EnvironmentObject private var state: AppState
    @State private var step: Int = 0 // 0 = languages, 1 = artists, 2 = loading
    @State private var selectedLanguages: Set<String> = []
    @State private var artistQuery: String = ""
    @State private var activeArtistFilter: String = "For You"
    @State private var candidateArtists: [KanyonArtistItem] = []
    @State private var selectedArtists: Set<String> = []
    @State private var isLoadingArtists = false
    @State private var pulseIndex = 0
    @State private var pulseTask: Task<Void, Never>?

    private let languages: [OnboardingLanguage] = [
        OnboardingLanguage(id: "Hindi", title: "Hindi", color: Color(red: 0xC8 / 255.0, green: 0x37 / 255.0, blue: 0x26 / 255.0)),
        OnboardingLanguage(id: "International", title: "International", color: Color(red: 0xC7 / 255.0, green: 0x7F / 255.0, blue: 0x1A / 255.0)),
        OnboardingLanguage(id: "Punjabi", title: "Punjabi", color: Color(red: 0x8F / 255.0, green: 0x24 / 255.0, blue: 0x7D / 255.0)),
        OnboardingLanguage(id: "Tamil", title: "Tamil", color: Color(red: 0xD2 / 255.0, green: 0xA8 / 255.0, blue: 0x4E / 255.0)),
        OnboardingLanguage(id: "Telugu", title: "Telugu", color: Color(red: 0x1C / 255.0, green: 0xB8 / 255.0, blue: 0x67 / 255.0)),
        OnboardingLanguage(id: "Malayalam", title: "Malayalam", color: Color(red: 0x99 / 255.0, green: 0xB3 / 255.0, blue: 0x9D / 255.0)),
        OnboardingLanguage(id: "Marathi", title: "Marathi", color: Color(red: 0x94 / 255.0, green: 0x68 / 255.0, blue: 0x47 / 255.0)),
        OnboardingLanguage(id: "Gujarati", title: "Gujarati", color: Color(red: 0xB8 / 255.0, green: 0x5E / 255.0, blue: 0x8A / 255.0)),
        OnboardingLanguage(id: "Bengali", title: "Bengali", color: Color(red: 0x4A / 255.0, green: 0x7B / 255.0, blue: 0xB5 / 255.0)),
        OnboardingLanguage(id: "Kannada", title: "Kannada", color: Color(red: 0xBA / 255.0, green: 0x1E / 255.0, blue: 0x2E / 255.0)),
    ]

    var body: some View {
        ZStack {
            if step == 2 {
                loadingStep
            } else {
                KanyonPalette.darkBackground.ignoresSafeArea()
                if step == 0 {
                    languageStep
                } else {
                    artistStep
                }
            }
        }
        .onDisappear {
            pulseTask?.cancel()
        }
    }

    private var languageStep: some View {
        ZStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("What music do you like?")
                        .font(.title2.bold())
                        .foregroundColor(.white)
                    Spacer()
                    Button("Skip") { finishOnboarding() }
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(Color(white: 0.78))
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)

                ScrollView {
                    let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
                    LazyVGrid(columns: cols, spacing: 12) {
                        ForEach(languages) { lang in
                            let selected = selectedLanguages.contains(lang.id)
                            Button {
                                if selected {
                                    selectedLanguages.remove(lang.id)
                                } else {
                                    selectedLanguages.insert(lang.id)
                                }
                            } label: {
                                ZStack(alignment: .topLeading) {
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(lang.color)
                                        .frame(height: 92)

                                    HStack {
                                        Text(lang.title)
                                            .font(.headline)
                                            .foregroundColor(.white)
                                        Spacer()
                                        if selected {
                                            Image(systemName: "checkmark")
                                                .font(.caption.bold())
                                                .foregroundColor(.black)
                                                .frame(width: 24, height: 24)
                                                .background(Color.white)
                                                .clipShape(Circle())
                                        }
                                    }
                                    .padding(12)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 90)
                }
            }

            if !selectedLanguages.isEmpty {
                Button {
                    step = 1
                    loadArtists(query: selectedLanguages.first.map { "\($0) singers" } ?? "top music artists")
                } label: {
                    Text("Next")
                        .font(.headline)
                        .foregroundColor(.black)
                        .padding(.horizontal, 44)
                        .padding(.vertical, 14)
                        .background(Color.white)
                        .cornerRadius(28)
                }
                .padding(.bottom, 24)
            }
        }
    }

    private var artistStep: some View {
        ZStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    Text("Choose 3 or more artists you like.")
                        .font(.title2.bold())
                        .foregroundColor(.white)
                    Spacer()
                    Button("Skip") { finishOnboarding() }
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(Color(white: 0.78))
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.black)
                    TextField("Search", text: $artistQuery)
                        .foregroundColor(.black)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .onSubmit {
                            let q = artistQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                            loadArtists(query: q.isEmpty ? "top music artists" : q)
                        }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Color.white)
                .cornerRadius(8)
                .padding(.horizontal, 16)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        artistFilterPill("For You", query: "popular music artists")
                        ForEach(Array(selectedLanguages).sorted(), id: \.self) { lang in
                            artistFilterPill(lang, query: "\(lang) music artists")
                        }
                    }
                    .padding(.horizontal, 16)
                }

                if isLoadingArtists {
                    Spacer()
                    HStack {
                        Spacer()
                        ProgressView().tint(KanyonPalette.spotifyGreen)
                        Spacer()
                    }
                    Spacer()
                } else {
                    ScrollView {
                        let cols = [
                            GridItem(.flexible(), spacing: 12),
                            GridItem(.flexible(), spacing: 12),
                            GridItem(.flexible(), spacing: 12),
                        ]
                        LazyVGrid(columns: cols, spacing: 18) {
                            ForEach(candidateArtists) { artist in
                                let picked = selectedArtists.contains(artist.id)
                                Button {
                                    if picked {
                                        selectedArtists.remove(artist.id)
                                    } else {
                                        selectedArtists.insert(artist.id)
                                    }
                                } label: {
                                    VStack(spacing: 6) {
                                        ZStack(alignment: .topTrailing) {
                                            CachedAsyncImage(urlString: artist.thumbnailUrl, contentMode: .fill, placeholderIcon: "person.fill")
                                                .frame(width: 92, height: 92)
                                                .clipShape(Circle())
                                                .overlay(
                                                    Circle().stroke(picked ? Color.white : Color.clear, lineWidth: 3)
                                                )
                                            if picked {
                                                Image(systemName: "checkmark")
                                                    .font(.caption2.bold())
                                                    .foregroundColor(.black)
                                                    .frame(width: 22, height: 22)
                                                    .background(Color.white)
                                                    .clipShape(Circle())
                                            }
                                        }
                                        Text(artist.name)
                                            .font(.caption.weight(.semibold))
                                            .foregroundColor(.white)
                                            .lineLimit(2)
                                            .multilineTextAlignment(.center)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 6)
                        .padding(.bottom, 96)
                    }
                }
            }

            if !selectedArtists.isEmpty {
                Button {
                    subscribeSelectedAndFinish()
                } label: {
                    Text("Done")
                        .font(.headline)
                        .foregroundColor(.black)
                        .padding(.horizontal, 44)
                        .padding(.vertical, 14)
                        .background(Color.white)
                        .cornerRadius(28)
                }
                .padding(.bottom, 24)
            }
        }
    }

    private func artistFilterPill(_ title: String, query: String) -> some View {
        let active = activeArtistFilter == title
        return Button {
            activeArtistFilter = title
            loadArtists(query: query)
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundColor(active ? .black : .white)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(active ? KanyonPalette.spotifyGreen : KanyonPalette.darkSurface)
                .cornerRadius(16)
        }
        .buttonStyle(.plain)
    }

    private var loadingStep: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 24) {
                HStack(spacing: 12) {
                    ForEach(0..<3, id: \.self) { idx in
                        Circle()
                            .fill(Color.white)
                            .frame(width: pulseIndex == idx ? 26 : 16, height: pulseIndex == idx ? 26 : 16)
                    }
                }
                Text("Finding music for you...")
                    .font(.headline)
                    .foregroundColor(.white)
            }
        }
        .onAppear {
            pulseTask = Task { @MainActor in
                for i in 0..<8 {
                    pulseIndex = i % 3
                    try? await Task.sleep(nanoseconds: 250_000_000)
                }
                state.completeOnboarding()
            }
        }
    }

    private func loadArtists(query: String) {
        isLoadingArtists = true
        KanyonCore.shared.search(query: query) { result, _ in
            let mapped = result.artists.map { KanyonArtistItem(from: $0) }
            Task { @MainActor in
                self.candidateArtists = mapped
                self.isLoadingArtists = false
            }
        }
    }

    private func subscribeSelectedAndFinish() {
        for artist in candidateArtists where selectedArtists.contains(artist.id) {
            state.toggleSubscribe(
                artistId: artist.id,
                name: artist.name,
                thumbnailUrl: artist.thumbnailUrl,
                currentlySubscribed: false
            )
        }
        step = 2
    }

    private func finishOnboarding() {
        step = 2
    }
}
