import AVFoundation
import PhotosUI
import SwiftData
import SwiftUI

struct ContentView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("recall.didOnboard") private var didOnboard = false
    @Query(sort: \Memory.createdAt, order: .reverse) private var memories: [Memory]
    @State private var model: LibraryViewModel
    @State private var selection: [PhotosPickerItem] = []
    @State private var showPhotos = false
    @State private var captureMode: CaptureMode?
    @State private var cameraPages: [Data] = []
    @State private var showCaptureOptions = false
    @State private var cameraPermissionDenied = false
    @State private var showsSettings = false
    @Environment(\.openURL) private var openURL

    let skipOnboarding: Bool

    init(model: LibraryViewModel? = nil, skipOnboarding: Bool = false) {
        _model = State(initialValue: model ?? LibraryViewModel())
        self.skipOnboarding = skipOnboarding
    }

    var body: some View {
        Group {
            if didOnboard || skipOnboarding {
                library
            } else {
                OnboardingView {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.28)) {
                        didOnboard = true
                    }
                }
            }
        }
        .sensoryFeedback(.success, trigger: model.feedback)
        .alert("Remino", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }

    private var library: some View {
        TabView {
            NavigationStack {
                DashboardView(memories: memories, onAdd: { showCaptureOptions = true })
                    .navigationTitle("Remino")
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("Settings", systemImage: "gearshape") { showsSettings = true }
                                .accessibilityIdentifier("library.settings")
                        }
                        ToolbarItem(placement: .primaryAction) {
                            Button("Add Memory", systemImage: "plus") { showCaptureOptions = true }
                                .accessibilityIdentifier("library.add")
                                .disabled(model.isImporting)
                        }
                    }
                    .memoryDestinations(model: model)
            }
            .tabItem { Label("Library", systemImage: "square.grid.2x2") }

            NavigationStack {
                SearchView(memories: memories, expander: model.queryExpander)
                    .memoryDestinations(model: model)
            }
            .tabItem { Label("Search", systemImage: "magnifyingglass") }

            NavigationStack {
                MemoryList(memories: memories.filter(\.isFavorite), emptyTitle: "No Favorites Yet",
                           emptyIcon: "heart", emptyMessage: "Tap the heart on any memory to keep it here.")
                    .navigationTitle("Favorites")
                    .memoryDestinations(model: model)
            }
            .tabItem { Label("Favorites", systemImage: "heart") }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if model.isImporting {
                ProgressView("Saving memories…")
                    .font(.subheadline)
                    .padding(10)
                    .frame(maxWidth: .infinity)
                    .background(.regularMaterial)
                    .accessibilityIdentifier("library.importProgress")
            }
        }
        .sheet(isPresented: $showsSettings) { SettingsView() }
        .confirmationDialog("Add a Memory", isPresented: $showCaptureOptions, titleVisibility: .visible) {
            Button("Take Photo") { requestCamera(.photo) }
            Button("Scan Document") { requestCamera(.document) }
            Button("Choose Photos") { showPhotos = true }
            Button("Cancel", role: .cancel) {}
        }
        .photosPicker(isPresented: $showPhotos, selection: $selection, maxSelectionCount: 10,
                      matching: .images, preferredItemEncoding: .current)
        .onChange(of: selection) { _, items in
            guard !items.isEmpty else { return }
            selection = []
            Task {
                await model.importImages(items, into: context) { item in
                    guard let data = try await item.loadTransferable(type: Data.self) else {
                        throw CaptureError.unreadableImage
                    }
                    return data
                }
            }
        }
        .fullScreenCover(item: $captureMode, onDismiss: importCameraPages) { mode in
            CameraCapture(mode: mode) { result in
                captureMode = nil
                switch result {
                case .success(let pages): cameraPages = pages
                case .failure: model.errorMessage = String(localized: "The camera couldn’t finish capturing. Try again.")
                }
            }
            .ignoresSafeArea()
        }
        .alert("Camera Access", isPresented: $cameraPermissionDenied) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Allow camera access in Settings to take photos or scan documents.")
        }
    }

    private func requestCamera(_ mode: CaptureMode) {
        guard !model.isImporting else { return }
        guard mode.isSupported else {
            model.errorMessage = String(localized: "This device can’t use this capture mode. You can still choose photos from your library.")
            return
        }
        Task {
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized:
                captureMode = mode
            case .notDetermined:
                if await AVCaptureDevice.requestAccess(for: .video) { captureMode = mode }
                else { cameraPermissionDenied = true }
            case .denied, .restricted:
                cameraPermissionDenied = true
            @unknown default:
                cameraPermissionDenied = true
            }
        }
    }

    private func importCameraPages() {
        let pages = cameraPages
        cameraPages = []
        Task { await model.importImages(pages, into: context) { $0 } }
    }
}

#Preview("Onboarding") {
    OnboardingView {}
}

#Preview("Library") {
    if let container = try? RecallStore.make(inMemory: true) {
        let _ = try? PreviewMemories.insert(into: container.mainContext)
        ContentView(skipOnboarding: true).modelContainer(container)
    }
}

#Preview("Library · Dark") {
    if let container = try? RecallStore.make(inMemory: true) {
        let _ = try? PreviewMemories.insert(into: container.mainContext)
        ContentView(skipOnboarding: true)
            .modelContainer(container)
            .preferredColorScheme(.dark)
    }
}
