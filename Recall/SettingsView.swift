import SwiftData
import SwiftUI

/// Public pages, served by GitHub Pages from the repository's docs folder, in the app's language.
enum AppLinks {
    private static let site = "https://hasanhazirbulan.github.io/remino/"

    static var privacyPolicy: URL? { privacyPolicy(language: interfaceLanguage) }
    static var support: URL? { support(language: interfaceLanguage) }

    static func privacyPolicy(language: String) -> URL {
        URL(string: site + (language == "tr" ? "tr/gizlilik/" : "privacy/"))!
    }

    static func support(language: String) -> URL {
        URL(string: site + (language == "tr" ? "tr/destek/" : "support/"))!
    }

    /// The language the interface is shown in, so the page matches the screen that links to it.
    private static var interfaceLanguage: String { Bundle.main.preferredLocalizations.first ?? "en" }
}

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var memoryCount = 0
    @State private var isExporting = false
    @State private var exportedFolder: URL?
    @State private var showsMover = false
    @State private var exportError: String?

    private var signedInToICloud: Bool { FileManager.default.ubiquityIdentityToken != nil }

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(signedInToICloud ? "iCloud Sync Is On" : "iCloud Sync Is Off")
                            Text(signedInToICloud
                                 ? "Your library syncs through your own iCloud account."
                                 : "Sign in to iCloud in the Settings app to sync your library. Until then, memories stay on this device.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: signedInToICloud ? "checkmark.icloud" : "icloud.slash")
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("settings.icloud")
                }

                Section {
                    LabeledContent("Memories", value: memoryCount.formatted())
                    Button {
                        Task { await export() }
                    } label: {
                        HStack {
                            Label("Export Library", systemImage: "square.and.arrow.up.on.square")
                            Spacer()
                            if isExporting { ProgressView() }
                        }
                    }
                    .disabled(isExporting || memoryCount == 0)
                    .accessibilityIdentifier("settings.export")
                } header: {
                    Text("Library")
                } footer: {
                    Text("Saves a folder to Files with every image and a memories.json file that lists titles, descriptions, tags, and recognized text.")
                }

                Section("Privacy") {
                    Text("Remino reads text and labels on this device. It has no account, ads, or analytics, and nothing you save is sent to the developer.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if let url = AppLinks.privacyPolicy {
                        Link(destination: url) { Label("Privacy Policy", systemImage: "hand.raised") }
                    }
                }

                Section("About") {
                    LabeledContent("Version", value: version)
                        .accessibilityIdentifier("settings.version")
                    if let url = AppLinks.support {
                        Link(destination: url) { Label("Support", systemImage: "questionmark.circle") }
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("settings.done")
                }
            }
            .task { memoryCount = (try? context.fetchCount(FetchDescriptor<Memory>())) ?? 0 }
            .fileMover(isPresented: $showsMover, file: exportedFolder) { result in
                if case .failure = result {
                    exportError = String(localized: "Remino couldn’t save the export. Try again.")
                }
                cleanUp()
            } onCancellation: {
                cleanUp()
            }
            .alert("Export Failed", isPresented: Binding(
                get: { exportError != nil },
                set: { if !$0 { exportError = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(exportError ?? "")
            }
        }
    }

    private func export() async {
        isExporting = true
        defer { isExporting = false }
        let container = context.container
        do {
            exportedFolder = try await Task.detached(priority: .userInitiated) {
                try LibraryExporter.export(from: container)
            }.value
            showsMover = true
        } catch {
            exportError = String(localized: "Remino couldn’t prepare the export. Check your device storage and try again.")
        }
    }

    private func cleanUp() {
        guard let folder = exportedFolder else { return }
        try? FileManager.default.removeItem(at: folder)
        exportedFolder = nil
    }
}

#Preview {
    if let container = try? RecallStore.make(inMemory: true) {
        let _ = try? PreviewMemories.insert(into: container.mainContext)
        SettingsView().modelContainer(container)
    }
}
