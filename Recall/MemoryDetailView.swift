import SwiftUI
import SwiftData

struct MemoryDetailView: View {
    let memory: Memory
    let model: LibraryViewModel
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var isEditing = false
    @State private var confirmsDeletion = false
    @State private var confirmsRecognition = false
    @State private var image: UIImage?
    /// The image is at most 760 x 540 points, so 2,048 pixels covers it at 3x.
    private static let maxPixels = 2048

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let image = image ?? MemoryImages.cached(memory.id, maxPixels: Self.maxPixels)
                    ?? MemoryImages.cached(memory.id, maxPixels: 180) {
                    // The row's thumbnail stands in until the full image is decoded.
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: 540)
                        .clipShape(.rect(cornerRadius: 18))
                        .accessibilityLabel("Saved image")
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text(memory.title)
                        .font(.largeTitle.bold())
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("detail.title")
                    Label {
                        Text(memory.category.title)
                    } icon: {
                        Image(systemName: memory.category.symbol)
                    }
                    .font(.subheadline.weight(.semibold))
                    Text(memory.createdAt, format: .dateTime.month(.wide).day().year())
                        .foregroundStyle(.secondary)
                }
                if !memory.notes.isEmpty { section("Description", content: memory.notes) }
                if !memory.tags.isEmpty {
                    section("Tags", content: ListFormatter.localizedString(byJoining: memory.tags))
                }
                if memory.extractedText.isEmpty {
                    recognizeButton("Recognize Text")
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        section("Recognized Text", content: memory.extractedText)
                        ViewThatFits(in: .horizontal) {
                            HStack { textActions }
                            VStack(alignment: .leading) { textActions }
                        }
                    }
                }
                Button("Delete Memory", systemImage: "trash", role: .destructive) {
                    confirmsDeletion = true
                }
                .padding(.top, 8)
            }
            .padding(20)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .background(RecallDesign.background)
        .task(id: memory.id) { await loadImage() }
        .navigationTitle("Memory")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                ShareLink(item: SharedMemoryImage(id: memory.id, title: memory.title, container: context.container),
                          preview: SharePreview(memory.title, image: sharePreview)) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .accessibilityIdentifier("detail.share")
                Button {
                    model.toggleFavorite(memory, in: context)
                } label: {
                    Image(systemName: memory.isFavorite ? "heart.fill" : "heart")
                        .contentTransition(.symbolEffect(.replace))
                }
                .accessibilityLabel(memory.isFavorite ? "Remove from Favorites" : "Add to Favorites")
                .accessibilityIdentifier("detail.favorite")
                Button("Edit") { isEditing = true }
                    .accessibilityIdentifier("detail.edit")
            }
        }
        .sheet(isPresented: $isEditing) {
            MemoryEditor(memory: memory, model: model)
        }
        .confirmationDialog("Recognize text again?", isPresented: $confirmsRecognition,
                            titleVisibility: .visible) {
            Button("Recognize Again") { recognize() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This replaces the current text, including any corrections you made.")
        }
        .alert("Delete this memory?", isPresented: $confirmsDeletion) {
            Button("Delete", role: .destructive) {
                if model.delete(memory, in: context) { dismiss() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the saved image and its details from Remino.")
        }
    }

    @ViewBuilder private var textActions: some View {
        Button("Copy Text", systemImage: "document.on.document") {
            UIPasteboard.general.setItems(
                [["public.utf8-plain-text": memory.extractedText]],
                options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(300)]
            )
        }
        .buttonStyle(.bordered)
        recognizeButton("Recognize Again")
    }

    /// Reads the saved image's text again. Text already there may hold the person's
    /// corrections, so replacing it is confirmed first.
    private func recognizeButton(_ title: LocalizedStringKey) -> some View {
        let isRunning = model.recognizingID == memory.id
        return Button {
            if memory.extractedText.isEmpty { recognize() } else { confirmsRecognition = true }
        } label: {
            Label {
                Text(title)
            } icon: {
                if isRunning { ProgressView() } else { Image(systemName: "text.viewfinder") }
            }
        }
        .buttonStyle(.bordered)
        .disabled(model.recognizingID != nil)
        .accessibilityIdentifier("detail.recognize")
    }

    private func recognize() {
        Task { await model.recognizeTextAgain(for: memory, in: context) }
    }

    private var sharePreview: Image {
        if let thumbnail = MemoryImages.cached(memory.id, maxPixels: 180) { return Image(uiImage: thumbnail) }
        return Image(systemName: memory.category.symbol)
    }

    /// Reads the stored image in a background context so the main actor never touches the large file.
    private func loadImage() async {
        let uuid = memory.id
        if let hit = MemoryImages.cached(uuid, maxPixels: Self.maxPixels) {
            image = hit
            return
        }
        guard let data = await MemoryFiles.imageData(for: uuid, in: context.container),
              !Task.isCancelled else { return }
        image = await MemoryImages.load(data, id: uuid, maxPixels: Self.maxPixels)
    }

    private func section(_ heading: LocalizedStringKey, content: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(heading).font(.headline).accessibilityAddTraits(.isHeader)
            Text(content)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        }
    }
}

private struct MemoryEditor: View {
    let memory: Memory
    let model: LibraryViewModel
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var draft: MemoryDraft

    init(memory: Memory, model: LibraryViewModel) {
        self.memory = memory
        self.model = model
        _draft = State(initialValue: MemoryDraft(memory))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Details") {
                    TextField("Title", text: $draft.title)
                        .accessibilityIdentifier("editor.title")
                    TextField("Description", text: $draft.notes, axis: .vertical)
                        .lineLimit(3...8)
                    Picker("Collection", selection: $draft.category) {
                        ForEach(MemoryCategory.allCases) { category in
                            Text(category.title).tag(category)
                        }
                    }
                }
                Section {
                    TextField("Tags", text: $draft.tags, axis: .vertical)
                } footer: {
                    Text("Separate tags with commas.")
                }
                Section {
                    TextField("Recognized Text", text: $draft.text, axis: .vertical)
                        .lineLimit(3...12)
                        .font(.callout.monospaced())
                        .accessibilityIdentifier("editor.text")
                } header: {
                    Text("Recognized Text")
                } footer: {
                    Text("Fix any words that were read wrong. Search uses this text.")
                }
            }
            .navigationTitle("Edit Memory")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if model.save(draft, to: memory, in: context) { dismiss() }
                    }
                    .disabled(draft.cleanTitle.isEmpty)
                }
            }
            .alert("Couldn’t Save Memory", isPresented: Binding(
                get: { model.errorMessage != nil },
                set: { if !$0 { model.errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(model.errorMessage ?? "")
            }
        }
    }
}
