import SwiftUI
import UIKit

struct SettingsSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var showAppLog = false
    @State private var exportURL: URL?
    @State private var showShareSheet = false

    var body: some View {
        NavigationView {
            Form {
                Section {
                    HStack(spacing: 12) {
                        Image("KanyonLogo")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 48, height: 48)
                            .cornerRadius(11)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Kanyon Play")
                                .font(.headline)
                            Text("v2.8.0 · iOS")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }

                if let account = state.account {
                    Section("Account") {
                        HStack(spacing: 12) {
                            UserAvatarBadge(account: account, size: 42)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(account.name)
                                    .font(.subheadline.weight(.semibold))
                                if !account.email.isEmpty {
                                    Text(account.email)
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }

                Section("CONTENT") {
                    Button {
                        state.openAccountPicker()
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("YouTube Account")
                                    .foregroundColor(.primary)
                                Text("Manage your YouTube Accounts")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }

                    Picker("Content Country", selection: $state.contentCountry) {
                        Text("India (IN)").tag("IN")
                        Text("United States (US)").tag("US")
                        Text("United Kingdom (GB)").tag("GB")
                        Text("Global (ZZ)").tag("ZZ")
                    }

                    Picker("Quality", selection: $state.audioQuality) {
                        ForEach(AudioQuality.allCases) { q in
                            Text(q.label).tag(q)
                        }
                    }

                    Button("Sync now") {
                        state.syncAllFromYouTubeMusic()
                        dismiss()
                    }
                }

                Section("Appearance") {
                    Picker("Theme", selection: $state.themeMode) {
                        ForEach(ThemeMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                }

                Section("About") {
                    HStack {
                        Text("Author")
                        Spacer()
                        Text("Aron JB").foregroundColor(.secondary)
                    }
                    Button("App log") {
                        showAppLog = true
                    }
                    Button("Export Log") {
                        exportLogFile()
                    }
                }

                Section {
                    Button("Log out", role: .destructive) {
                        state.logout()
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                }

                Section {
                    VStack(spacing: 4) {
                        Text("@2026 Kanyon Play v2.8.0")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                        Text("Aron JB")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $showAppLog) {
                NavigationView {
                    ScrollView {
                        Text(AppDiagnosticsLog.shared.exportText())
                            .font(.system(.caption, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                    }
                    .navigationTitle("App log")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .navigationBarLeading) {
                            Button("Export") {
                                exportLogFile()
                            }
                        }
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button("Close") { showAppLog = false }
                        }
                    }
                }
                .navigationViewStyle(.stack)
            }
            .sheet(isPresented: $showShareSheet) {
                if let url = exportURL {
                    ActivityShareView(items: [url])
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private func exportLogFile() {
        let logText = AppDiagnosticsLog.shared.exportText()
        let fileName = "kanyonplay-log-\(Int(Date().timeIntervalSince1970)).txt"
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        do {
            try logText.write(to: tempURL, atomically: true, encoding: .utf8)
            exportURL = tempURL
            showShareSheet = true
        } catch {
            // Ignore write failure cleanly.
        }
    }
}

private struct ActivityShareView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
