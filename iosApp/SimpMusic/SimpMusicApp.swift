import SwiftUI
import AVFAudio
import KanyonCore

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
        } catch {
            // Retried when playback starts.
        }
        return true
    }
}

@main
struct SimpMusicApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var appState = AppState()

    init() {
        KanyonCore.shared.initialize()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if !appState.authChecked {
                    Color(red: 0x12 / 255.0, green: 0x12 / 255.0, blue: 0x12 / 255.0)
                        .ignoresSafeArea()
                } else if appState.isYouTubeLoggedIn {
                    if appState.onboardingCompleted {
                        ContentView()
                            .environmentObject(appState)
                    } else {
                        OnboardingView()
                            .environmentObject(appState)
                    }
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
