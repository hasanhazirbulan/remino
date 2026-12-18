import SwiftData
import SwiftUI

@main
struct RecallApp: App {
    private let container: ModelContainer?
    private let seeded: Bool
    private let preferences: UserDefaults

    init() {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        let seeded = arguments.contains("--seed-library")
        let testOnboarding = arguments.contains("--test-onboarding")
        self.seeded = seeded
        if testOnboarding, let testPreferences = UserDefaults(suiteName: "Recall.OnboardingTests") {
            testPreferences.removeObject(forKey: "recall.didOnboard")
            preferences = testPreferences
        } else {
            preferences = .standard
        }
        do {
            let store = try RecallStore.make(inMemory: seeded || testOnboarding)
            if seeded { try PreviewMemories.insert(into: store.mainContext) }
            container = store
        } catch {
            container = nil
        }
        #else
        seeded = false
        preferences = .standard
        container = try? RecallStore.make()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            if let container {
                ContentView(skipOnboarding: seeded)
                    .modelContainer(container)
                    .defaultAppStorage(preferences)
            } else {
                ContentUnavailableView(
                    "Library Unavailable", systemImage: "externaldrive.badge.exclamationmark",
                    description: Text("Recall couldn’t open the local library. Check your device storage and reopen Recall.")
                )
            }
        }
    }
}

enum RecallStore {
    static func make(inMemory: Bool = false) throws -> ModelContainer {
        let configuration = ModelConfiguration("Recall", isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        return try ModelContainer(for: Memory.self, configurations: configuration)
    }
}
