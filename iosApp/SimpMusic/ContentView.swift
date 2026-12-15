import SwiftUI
import ComposeApp

/// Safe-boot root container: renders an immediate #000000 black view on launch so UIKit / launchd
/// receives a live frame right away, then mounts ComposeRoot after launch finishes.
struct ContentView: View {
    @State private var isReady = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if isReady {
                ComposeRoot()
                    .ignoresSafeArea()
            }
        }
        .onAppear {
            if !isReady {
                DispatchQueue.main.async {
                    isReady = true
                }
            }
        }
    }
}

struct ComposeRoot: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UIViewController {
        let controller = MainViewControllerKt.MainViewController()
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "--playback-smoke-test"), index + 1 < arguments.count {
            IosPlaybackSmokeTestKt.startIosPlaybackSmokeTest(url: arguments[index + 1])
        }
        #endif
        // The first activation can come before Koin exists; ask again once it does.
        IosAppHooksKt.iosAppDidBecomeActive()
        return controller
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {}
}
