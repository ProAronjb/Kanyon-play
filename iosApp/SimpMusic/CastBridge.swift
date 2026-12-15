import Foundation
import ComposeApp

/// No-op Cast bridge for iOS builds without GoogleCastStatic (eliminates iOS 16+ AVRouting/Network
/// dependencies while keeping native iOS AVPlayer and AirPlay routing intact).
final class GoogleCastBridge: NSObject, CastBridge {
    static let shared = GoogleCastBridge()

    static func setUp() {
        IosAppHooksKt.iosSetCastBridge(bridge: shared)
    }

    func startDiscovery() {}
    func stopDiscovery() {}
    func connect(id: String) {}
    func disconnect() {}
    func load(url: String, contentType: String, title: String, artist: String, artworkUrl: String?,
              positionMs: Int64, autoplay: Bool) {}
    func play() {}
    func pause() {}
    func seek(positionMs: Int64) {}
}
