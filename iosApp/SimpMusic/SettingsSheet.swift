import SwiftUI
import KanyonCore

struct SettingsSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var showAppLog = false

    var body: some View {
        NavigationView {
            Form {
                if let account = state.account {
                    Section {
                        HStack(spacing: 12) {
                            UserAvatarBadge(account: account, size: 46)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(account.name)
                                    .font(.headline)
                                if !account.email.isEmpty {
                                    Text(account.email)
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                        .padding(.vertical, 4)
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
                        Text(KanyonCore.shared.getLogText())
                            .font(.system(.caption, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                    }
                    .navigationTitle("App log")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button("Close") { showAppLog = false }
                        }
                    }
                }
                .navigationViewStyle(.stack)
            }
        }
        .navigationViewStyle(.stack)
    }
}
