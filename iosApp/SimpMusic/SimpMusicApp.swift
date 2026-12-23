import SwiftUI
import AVFAudio

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
        } catch {
            AppDiagnosticsLog.shared.log("Audio", "Initial AVAudioSession setup skipped: \(error.localizedDescription)")
        }
        return true
    }
}

@main
struct SimpMusicApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            Group {
                if !appState.authChecked {
                    Color(red: 0x12 / 255.0, green: 0x12 / 255.0, blue: 0x12 / 255.0)
                        .ignoresSafeArea()
                } else if appState.isYouTubeLoggedIn {
                    ContentView()
                        .environmentObject(appState)
                } else {
                    AuthGateView { cookie in
                        appState.handleYouTubeLogin(cookie: cookie)
                    }
                }
            }
            .preferredColorScheme(appState.themeMode.colorScheme)
        }
        .onChange(of: scenePhase) { phase in
            appState.setSceneActive(phase == .active)
        }
    }
}
