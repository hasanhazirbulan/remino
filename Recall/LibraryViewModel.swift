import Foundation
import Observation
import SwiftData

@MainActor
@Observable
final class LibraryViewModel {
    private let analyzer: any ImageAnalyzing
    let queryExpander: any QueryExpanding
    private(set) var isImporting = false
    private(set) var feedback = 0
    var errorMessage: String?

    init(analyzer: any ImageAnalyzing = VisionImageAnalyzer(),
         queryExpander: any QueryExpanding = OnDeviceQueryExpander()) {
        self.analyzer = analyzer
        self.queryExpander = queryExpander
    }

    func importImages<Source>(_ sources: [Source], into context: ModelContext,
                              load: (Source) async throws -> Data) async {
        guard !isImporting, !sources.isEmpty else { return }
        isImporting = true
        defer { isImporting = false }
        var failures = 0
        for source in sources {
            do {
                try Task.checkCancellation()
                let analyzed = try await analyzer.analyze(load(source))
                try Task.checkCancellation()
                let category = MemoryClassifier.category(text: analyzed.text, labels: analyzed.labels)
                let firstLine = analyzed.text.split(whereSeparator: \.isNewline).first
                let title = firstLine.map { String($0.prefix(80)) }
                    ?? analyzed.labels.first?.capitalized
                    ?? String(localized: "Untitled Memory")
                let memory = Memory(title: title, tags: analyzed.labels, extractedText: analyzed.text,
                                    category: category, imageData: analyzed.image,
                                    thumbnailData: analyzed.thumbnail)
                if !commit(in: context, reportsError: false, changes: { context.insert(memory) }) {
                    failures += 1
                }
            } catch is CancellationError {
                return
            } catch {
                failures += 1
            }
        }
        if failures > 0 {
            errorMessage = String(localized: "Some images couldn’t be saved (\(failures)). You can try importing them again.")
        }
    }

    func save(_ draft: MemoryDraft, to memory: Memory, in context: ModelContext) -> Bool {
        guard !draft.cleanTitle.isEmpty else { return false }
        return commit(in: context) {
            memory.title = draft.cleanTitle
            memory.notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
            memory.tags = draft.cleanTags
            memory.category = draft.category
            memory.extractedText = draft.text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    /// The memory whose text is being read again, if any.
    private(set) var recognizingID: UUID?

    /// Reads the saved image's text again, so older memories get the current recognition.
    /// Only the text changes; the title, collection, and tags may have been edited by hand.
    func recognizeTextAgain(for memory: Memory, in context: ModelContext) async {
        guard recognizingID == nil else { return }
        recognizingID = memory.id
        defer { recognizingID = nil }
        do {
            guard let data = await MemoryFiles.imageData(for: memory.id, in: context.container) else {
                throw CaptureError.unreadableImage
            }
            let text = try await analyzer.recognizeText(in: data)
            if commit(in: context, changes: { memory.extractedText = text }), text.isEmpty {
                errorMessage = String(localized: "No text was found in this image.")
            }
        } catch is CancellationError {
            return
        } catch {
            errorMessage = String(localized: "Remino couldn’t read this image. Try again.")
        }
    }

    func toggleFavorite(_ memory: Memory, in context: ModelContext) {
        commit(in: context) { memory.isFavorite.toggle() }
    }

    func delete(_ memory: Memory, in context: ModelContext) -> Bool {
        commit(in: context) { context.delete(memory) }
    }

    @discardableResult
    private func commit(in context: ModelContext, reportsError: Bool = true, changes: () -> Void) -> Bool {
        changes()
        do {
            try context.save()
            feedback += 1
            return true
        } catch {
            context.rollback()
            if reportsError {
                errorMessage = String(localized: "Remino couldn’t save this change. Try again.")
            }
            return false
        }
    }
}
