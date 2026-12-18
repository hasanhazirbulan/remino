import Foundation
import SwiftData
import Testing
import UIKit
@testable import Recall

struct RecallTests {
    @Test(arguments: [
        ("Subtotal 15.50", MemoryCategory.receipts),
        ("Boarding pass, Gate 4", .travel),
        ("Lemon pasta recipe", .food),
        ("Meeting NOTES", .notes),
        ("Rental agreement", .documents),
        ("Mountain sunrise", .photos)
    ])
    func categorizesText(text: String, category: MemoryCategory) {
        #expect(MemoryClassifier.category(text: text, labels: []) == category)
    }

    @Test func searchesEachFieldAndRanksDirectMatches() {
        let memory = Memory(title: "Corner Café", notes: "Saturday breakfast", tags: ["oat milk"],
                            extractedText: "Subtotal 13.50", category: .receipts,
                            imageData: Data(), thumbnailData: Data())
        let entry = MemorySearch.Entry(memory)
        for query in ["cafe", "Saturday", "oat milk", "13.50", "show me the receipt from Saturday"] {
            #expect(MemorySearch.score(entry, query: query) > 100)
        }
        #expect(MemorySearch.score(entry, query: "subway") == 0)
        #expect(MemorySearch.score(entry, query: "brunch", alternatives: ["breakfast"]) > 0)
    }

    @Test @MainActor func importsDespiteBadImageThenEditsFavoritesAndDeletes() async throws {
        let store = try RecallStore.make(inMemory: true)
        let context = store.mainContext
        let model = LibraryViewModel(analyzer: FakeAnalyzer())
        await model.importImages([Data(), Data([1])], into: context) { $0 }
        let memory = try #require(context.fetch(FetchDescriptor<Memory>()).first)
        #expect(memory.category == .receipts)
        #expect(model.errorMessage != nil)
        #expect(!model.isImporting)

        var draft = MemoryDraft(memory)
        draft.title = "  Groceries  "
        draft.tags = " market, Market, fruit "
        draft.category = .food
        draft.notes = "Saturday supplies"
        #expect(model.save(draft, to: memory, in: context))
        model.toggleFavorite(memory, in: context)

        let reloaded = try #require(ModelContext(store).fetch(FetchDescriptor<Memory>()).first)
        #expect(reloaded.title == "Groceries")
        #expect(reloaded.notes == "Saturday supplies")
        #expect(reloaded.tags == ["market", "fruit"])
        #expect(reloaded.category == .food)
        #expect(reloaded.isFavorite)

        #expect(model.delete(memory, in: context))
        #expect(try context.fetchCount(FetchDescriptor<Memory>()) == 0)
    }

    @Test @MainActor func diskStoreReopensWithImageAndMetadata() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let configuration = ModelConfiguration(
            "RecallTest", schema: RecallStore.schema, url: directory.appendingPathComponent("Recall.store"),
            cloudKitDatabase: .none
        )
        let image = PreviewMemories.makeImage("FIELD NOTES", color: .systemIndigo)
        do {
            let store = try RecallStore.open(configuration)
            store.mainContext.insert(Memory(title: "Field Notes", tags: ["garden"], extractedText: "FIELD NOTES",
                                            category: .notes, imageData: image, thumbnailData: image))
            try store.mainContext.save()
        }
        let reopened = try RecallStore.open(configuration)
        let memory = try #require(reopened.mainContext.fetch(FetchDescriptor<Memory>()).first)
        #expect(memory.title == "Field Notes")
        #expect(memory.tags == ["garden"])
        #expect(memory.extractedText == "FIELD NOTES")
        #expect(memory.imageData == image)
    }

    @Test @MainActor func migratesVersionOneStoreWithoutLosingData() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("Recall.store")
        let image = Data([1, 2, 3])

        do {
            let v1 = Schema(versionedSchema: RecallSchemaV1.self)
            let store = try ModelContainer(for: v1, configurations: ModelConfiguration(
                "Recall", schema: v1, url: url, cloudKitDatabase: .none))
            store.mainContext.insert(RecallSchemaV1.Memory(title: "Old Receipt", categoryRaw: "receipts",
                                                           imageData: image))
            try store.mainContext.save()
        }

        let migrated = try RecallStore.open(ModelConfiguration(
            "Recall", schema: RecallStore.schema, url: url, cloudKitDatabase: .none))
        let memory = try #require(migrated.mainContext.fetch(FetchDescriptor<Memory>()).first)
        #expect(memory.title == "Old Receipt")
        #expect(memory.category == .receipts)
        #expect(memory.imageData == image)
    }

    /// CloudKit rejects unique constraints and attributes without defaults when the store loads.
    @Test @MainActor func modelIsCloudKitCompatible() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        _ = try RecallStore.open(ModelConfiguration(
            "Recall", schema: RecallStore.schema, url: directory.appendingPathComponent("Recall.store"),
            cloudKitDatabase: .private("iCloud.com.hasanovic.recall")))
    }

    @Test @MainActor func visionRecognizesPrintedText() async throws {
        let data = PreviewMemories.makeImage("CORNER CAFE\nSUBTOTAL 13.50", color: .systemTeal)
        let analyzed = try await VisionImageAnalyzer().analyze(data)
        #expect(analyzed.text.localizedCaseInsensitiveContains("SUBTOTAL"))
        #expect(!analyzed.thumbnail.isEmpty)
        #expect(MemoryClassifier.category(text: analyzed.text, labels: analyzed.labels) == .receipts)
    }
}

private struct FakeAnalyzer: ImageAnalyzing {
    func analyze(_ data: Data) async throws -> AnalyzedImage {
        guard !data.isEmpty else { throw CaptureError.unreadableImage }
        return AnalyzedImage(image: data, thumbnail: data, text: "Market Receipt\nSubtotal 10.00",
                             labels: ["market"])
    }
}
