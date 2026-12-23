import SwiftUI
import UIKit

@MainActor
final class ImageCache {
    static let shared = ImageCache()
    private let memory = NSCache<NSString, UIImage>()
    private let session: URLSession

    private init() {
        memory.countLimit = 180
        memory.totalCostLimit = 48 * 1024 * 1024 // 48 MB cap keeps iOS 15 jetsam happy.
        let urlCache = URLCache(memoryCapacity: 16 * 1024 * 1024, diskCapacity: 120 * 1024 * 1024)
        let config = URLSessionConfiguration.default
        config.urlCache = urlCache
        config.requestCachePolicy = .returnCacheDataElseLoad
        self.session = URLSession(configuration: config)
    }

    func cachedImage(for urlString: String) -> UIImage? {
        memory.object(forKey: urlString as NSString)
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
            let cost = data.count
            memory.setObject(image, forKey: urlString as NSString, cost: cost)
            return image
        } catch {
            return nil
        }
    }
}

/// Width-safe cached image view: uses `Color.clear.overlay(...)` so huge intrinsic image dimensions
/// never expand parent SwiftUI `ScrollView` / `VStack` widths (prevents iOS 15 horizontal overflow).
struct CachedAsyncImage: View {
    let urlString: String
    var contentMode: ContentMode = .fill
    var placeholderIcon: String = "music.note"

    @State private var loadedImage: UIImage?

    var body: some View {
        Color.clear
            .overlay(
                Group {
                    if let image = loadedImage ?? ImageCache.shared.cachedImage(for: urlString) {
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
            .task(id: urlString) {
                if let hit = ImageCache.shared.cachedImage(for: urlString) {
                    loadedImage = hit
                    return
                }
                loadedImage = await ImageCache.shared.loadImage(from: urlString)
            }
    }
}
