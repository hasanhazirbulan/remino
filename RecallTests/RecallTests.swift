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
        ("Mountain sunrise", .photos),
        ("ARA TOPLAM 120,50 TL\nKDV %20", .receipts),
        ("Elektrik faturası", .receipts),
        ("Biniş kartı · Kapı 12", .travel),
        ("Mercimek çorbası tarifi", .food),
        ("Yapılacaklar listesi", .notes),
        ("Kira sözleşmesi", .documents),
        ("Trendyol kampanya afişi", .photos)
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

    @Test func searchesTurkishTextWithSuffixesAndDotlessI() {
        let memory = Memory(title: "Kahvaltı", notes: "Cumartesi pazarı", tags: ["market"],
                            extractedText: "FATURA\nKAHVALTI TABAĞI 240,00\nTOPLAM 240,00", category: .receipts,
                            imageData: Data(), thumbnailData: Data())
        let entry = MemorySearch.Entry(memory)
        for query in ["kahvaltı", "KAHVALTI", "faturalarım", "pazar", "bana cumartesi kahvaltısını göster",
                      "receipt", "fiş"] {
            #expect(MemorySearch.score(entry, query: query) > 100, "\(query)")
        }
        #expect(MemorySearch.score(entry, query: "uçak") == 0)
    }

    @Test func suffixStrippingDoesNotWidenDirectMatches() {
        let passport = Memory(title: "Passport scan", category: .travel, imageData: Data(), thumbnailData: Data())
        #expect(MemorySearch.score(.init(passport), query: "pasta") == 0)
        #expect(MemorySearch.stems("faturalarim").contains("fatura"))
    }

    @Test func ranksByScoreThenNewest() {
        func item(_ id: Int, title: String, text: String = "", daysAgo: Double) -> MemorySearch.Indexed<Int> {
            MemorySearch.Indexed(id: id, createdAt: .now.addingTimeInterval(-daysAgo * 86_400), entry: MemorySearch.Entry(
                title: title, notes: "", tags: [], text: text, category: "photos"))
        }
        let index = [
            item(1, title: "Old coffee receipt", daysAgo: 9),
            item(2, title: "Market", text: "coffee beans", daysAgo: 1),
            item(3, title: "New coffee receipt", daysAgo: 2),
            item(4, title: "Mountain", daysAgo: 0)
        ]
        // Title matches outrank text matches; newer first among equal scores; non-matches are dropped.
        #expect(MemorySearch.rank(index, query: "coffee") == [3, 1, 2])
        #expect(MemorySearch.rank(index, query: "kahve") == [3, 1, 2])
    }

    @Test @MainActor func decodesImagesAtDisplaySize() throws {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 3200, height: 1600),
                                               format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }())
        let data = renderer.jpegData(withCompressionQuality: 0.8) { context in
            UIColor.systemTeal.setFill(); context.fill(CGRect(x: 0, y: 0, width: 3200, height: 1600))
        }
        let image = try #require(MemoryImages.decode(data, maxPixels: 180))
        #expect(max(image.size.width * image.scale, image.size.height * image.scale) <= 180)
        #expect(MemoryImages.decode(Data([1, 2, 3]), maxPixels: 180) == nil)
    }

    @Test func makesSafeFileNames() {
        #expect(MemoryFiles.fileName(for: "Trip: Lisbon/Porto") == "Trip Lisbon Porto")
        #expect(MemoryFiles.fileName(for: "  ...  ") == String(localized: "Untitled Memory"))
        #expect(MemoryFiles.fileName(for: String(repeating: "a", count: 90)).count == 60)
    }

    @Test @MainActor func exportsImagesAndIndexWithUniqueNames() throws {
        let store = try RecallStore.make(inMemory: true)
        let context = store.mainContext
        for (title, byte) in [("Receipt", UInt8(1)), ("receipt", 2), ("Trip/Plan", 3)] {
            context.insert(Memory(title: title, tags: ["t"], extractedText: "text \(byte)", category: .receipts,
                                  imageData: Data([byte]), thumbnailData: Data()))
        }
        try context.save()
        let parent = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: parent) }

        let folder = try LibraryExporter.export(from: store, into: parent)
        let index = try JSONDecoder.iso8601.decode([LibraryExporter.Record].self,
                                                   from: Data(contentsOf: folder.appendingPathComponent("memories.json")))
        #expect(index.count == 3)
        #expect(Set(index.map(\.image)).count == 3)
        #expect(index.contains { $0.image == "Trip Plan.jpg" })
        for record in index {
            let data = try Data(contentsOf: folder.appendingPathComponent(record.image))
            #expect(data == Data([UInt8(record.recognizedText.split(separator: " ").last!)!]))
        }
        // Exporting again on the same day replaces the folder instead of mixing files.
        #expect(try LibraryExporter.export(from: store, into: parent) == folder)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 4)
    }

    @Test @MainActor func readsImageDataInBackground() async throws {
        let store = try RecallStore.make(inMemory: true)
        let memory = Memory(title: "Scan", category: .documents, imageData: Data([7, 8]), thumbnailData: Data())
        store.mainContext.insert(memory)
        try store.mainContext.save()
        #expect(await MemoryFiles.imageData(for: memory.id, in: store) == Data([7, 8]))
        #expect(await MemoryFiles.imageData(for: UUID(), in: store) == nil)
    }

    @Test func linksToPagesInTheInterfaceLanguage() {
        #expect(AppLinks.privacyPolicy(language: "en").absoluteString == "https://hasanhazirbulan.github.io/remino/privacy/")
        #expect(AppLinks.privacyPolicy(language: "tr").absoluteString == "https://hasanhazirbulan.github.io/remino/tr/gizlilik/")
        #expect(AppLinks.support(language: "en").absoluteString == "https://hasanhazirbulan.github.io/remino/support/")
        #expect(AppLinks.support(language: "tr").absoluteString == "https://hasanhazirbulan.github.io/remino/tr/destek/")
        #expect(AppLinks.support(language: "de") == AppLinks.support(language: "en"))
    }

    @Test func bundlesTurkishTranslations() throws {
        let path = try #require(Bundle(for: RecallBundleToken.self).path(forResource: "tr", ofType: "lproj"))
        let turkish = try #require(Bundle(path: path))
        #expect(turkish.localizedString(forKey: "Library", value: nil, table: nil) == "Kütüphane")
        #expect(turkish.localizedString(forKey: "Memories: %lld", value: nil, table: nil) == "Kayıt sayısı: %lld")
        #expect(turkish.localizedString(forKey: "NSCameraUsageDescription", value: nil, table: "InfoPlist")
                .hasPrefix("Remino, kütüphanenize"))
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
        #expect(draft.text == "Market Receipt\nSubtotal 10.00")
        draft.text = "Market Receipt\nSubtotal 12.00\n"
        #expect(model.save(draft, to: memory, in: context))
        model.toggleFavorite(memory, in: context)

        let reloaded = try #require(ModelContext(store).fetch(FetchDescriptor<Memory>()).first)
        #expect(reloaded.title == "Groceries")
        #expect(reloaded.notes == "Saturday supplies")
        #expect(reloaded.tags == ["market", "fruit"])
        #expect(reloaded.category == .food)
        #expect(reloaded.extractedText == "Market Receipt\nSubtotal 12.00")
        #expect(reloaded.isFavorite)

        #expect(model.delete(memory, in: context))
        #expect(try context.fetchCount(FetchDescriptor<Memory>()) == 0)
    }

    @Test @MainActor func recognizesTextAgainWithoutTouchingEdits() async throws {
        let store = try RecallStore.make(inMemory: true)
        let context = store.mainContext
        let model = LibraryViewModel(analyzer: FakeAnalyzer())
        let memory = Memory(title: "My receipt", tags: ["mine"], extractedText: "Markct Rcceipt",
                            category: .documents, imageData: Data([1]), thumbnailData: Data([1]))
        let blank = Memory(title: "No image", extractedText: "kept", category: .photos,
                           imageData: Data(), thumbnailData: Data())
        context.insert(memory)
        context.insert(blank)
        try context.save()

        await model.recognizeTextAgain(for: memory, in: context)
        #expect(memory.extractedText == "Market Receipt\nSubtotal 10.00")
        #expect(memory.title == "My receipt")
        #expect(memory.tags == ["mine"])
        #expect(memory.category == .documents)
        #expect(model.errorMessage == nil)
        #expect(model.recognizingID == nil)

        await model.recognizeTextAgain(for: blank, in: context)
        #expect(blank.extractedText == "kept")
        #expect(model.errorMessage != nil)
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

    /// Lines as Vision returns them for a receipt photographed tilted: item names first,
    /// then the price column, each box higher toward the right.
    @Test func joinsPricesToTheirItemsOnATiltedReceipt() {
        let tilt: CGFloat = 0.06
        func line(_ text: String, x: CGFloat, row: Int, width: CGFloat) -> RecognizedLayout.Line {
            let y = 0.8 - CGFloat(row) * 0.06 + tilt * x
            let box = CGRect(x: x, y: y, width: width, height: 0.03 + tilt * width)
            return .init(text: text, box: box, from: CGPoint(x: x, y: y + 0.03 + tilt * width),
                         to: CGPoint(x: x + width, y: y + 0.03 + tilt * (2 * width)))
        }
        let text = RecognizedLayout.text(from: [
            line("CORNER  CAFÉ", x: 0.2, row: 0, width: 0.4),
            line("Flat White", x: 0.2, row: 1, width: 0.25),
            line("Spinach Pastry", x: 0.2, row: 2, width: 0.3),
            line("•••", x: 0.2, row: 3, width: 0.1),
            line("8.00", x: 0.7, row: 1, width: 0.1),
            line("TOTAL", x: 0.2, row: 4, width: 0.12),
            line("5.50", x: 0.7, row: 2, width: 0.1),
            line("13.50", x: 0.7, row: 4, width: 0.1)
        ])
        #expect(text == "CORNER CAFÉ\nFlat White 8.00\nSpinach Pastry 5.50\nTOTAL 13.50")
    }

    @Test func keepsColumnsOfWordsApart() {
        func line(_ text: String, x: CGFloat, row: Int) -> RecognizedLayout.Line {
            .init(text: text, box: CGRect(x: x, y: 0.8 - CGFloat(row) * 0.05, width: 0.2, height: 0.03))
        }
        let text = RecognizedLayout.text(from: [
            line("left column first", x: 0.05, row: 0), line("ends in 2024", x: 0.05, row: 1),
            line("right column first", x: 0.55, row: 0), line("page 12", x: 0.55, row: 1)
        ])
        #expect(text == "left column first\nends in 2024\nright column first\npage 12")
    }

    @Test @MainActor func visionRecognizesTurkishReceipt() async throws {
        let data = PreviewMemories.makeImage("KAHVE DÜKKANI\nFATURA NO 4821\nARA TOPLAM 185,00", color: .systemTeal)
        let analyzed = try await VisionImageAnalyzer().analyze(data)
        #expect(MemorySearch.tokens(analyzed.text).contains("fatura"))
        #expect(MemoryClassifier.category(text: analyzed.text, labels: analyzed.labels) == .receipts)
    }

    @Test @MainActor func visionRecognizesPrintedText() async throws {
        let data = PreviewMemories.makeImage("CORNER CAFE\nSUBTOTAL 13.50", color: .systemTeal)
        let analyzed = try await VisionImageAnalyzer().analyze(data)
        #expect(analyzed.text.localizedCaseInsensitiveContains("SUBTOTAL"))
        #expect(!analyzed.thumbnail.isEmpty)
        #expect(MemoryClassifier.category(text: analyzed.text, labels: analyzed.labels) == .receipts)
    }
}

private extension JSONDecoder {
    static var iso8601: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

/// Any class from the app module, to find the app bundle from the test bundle.
private typealias RecallBundleToken = Memory

private struct FakeAnalyzer: ImageAnalyzing {
    func analyze(_ data: Data) async throws -> AnalyzedImage {
        guard !data.isEmpty else { throw CaptureError.unreadableImage }
        return AnalyzedImage(image: data, thumbnail: data, text: "Market Receipt\nSubtotal 10.00",
                             labels: ["market"])
    }
}
