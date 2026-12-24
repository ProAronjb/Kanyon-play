import SwiftUI
import UIKit

@MainActor
final class ImageCache {
    static let shared = ImageCache()
    private let memory = NSCache<NSString, UIImage>()
    private let session: URLSession

    private init() {
        memory.countLimit = 180
        memory.totalCostLimit = 48 * 1024 * 1024
        let urlCache = URLCache(memoryCapacity: 16 * 1024 * 1024, diskCapacity: 120 * 1024 * 1024)
        let config = URLSessionConfiguration.default
        config.urlCache = urlCache
        config.requestCachePolicy = .returnCacheDataElseLoad
        self.session = URLSession(configuration: config)
    }

    func cachedImage(for urlString: String) -> UIImage? {
        guard !urlString.isEmpty else { return nil }
        return memory.object(forKey: urlString as NSString)
    }

    func loadImage(from urlString: String) async -> UIImage? {
        guard !urlString.isEmpty, let url = URL(string: urlString) else { return nil }
        if let hit = memory.object(forKey: urlString as NSString) {
            return hit
        }
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let image = UIImage(data: data) else {
                return nil
            }
            memory.setObject(image, forKey: urlString as NSString, cost: data.count)
            return image
        } catch {
            return nil
        }
    }
}

/// Width-safe cached image view that immediately displays any cached fallback thumbnail
/// (e.g. `544x544` from Home/Search) while upgrading seamlessly to high-res `720x720`.
struct CachedAsyncImage: View {
    let urlString: String
    var contentMode: ContentMode = .fill
    var placeholderIcon: String = "music.note"
    var fallbackUrlString: String = ""

    @State private var loadedImage: UIImage?

    var body: some View {
        let instant = loadedImage
            ?? ImageCache.shared.cachedImage(for: urlString)
            ?? ImageCache.shared.cachedImage(for: fallbackUrlString)

        Color.clear
            .overlay(
                Group {
                    if let image = instant {
                        Image(uiImage: image)
                            .resizable()
                            .aspectRatio(contentMode: contentMode)
                    } else {
                        ZStack {
                            Color(white: 0.14)
                            Image(systemName: placeholderIcon)
                                .foregroundColor(.gray)
                        }
                    }
                }
            )
            .clipped()
            .task(id: "\(urlString)|\(fallbackUrlString)") {
                if let hit = ImageCache.shared.cachedImage(for: urlString) {
                    loadedImage = hit
                    return
                }
                if !fallbackUrlString.isEmpty, let fb = ImageCache.shared.cachedImage(for: fallbackUrlString) {
                    loadedImage = fb
                }
                if let highRes = await ImageCache.shared.loadImage(from: urlString) {
                    loadedImage = highRes
                } else if !fallbackUrlString.isEmpty,
                          let fbLoaded = await ImageCache.shared.loadImage(from: fallbackUrlString) {
                    loadedImage = fbLoaded
                }
            }
    }
}
