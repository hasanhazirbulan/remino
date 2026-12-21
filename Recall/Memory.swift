import Foundation
import SwiftData

enum MemoryCategory: String, CaseIterable, Identifiable, Sendable {
    case receipts, documents, travel, food, notes, photos

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .receipts: "Receipts"
        case .documents: "Documents"
        case .travel: "Travel"
        case .food: "Food"
        case .notes: "Notes"
        case .photos: "Photos"
        }
    }

    var symbol: String {
        switch self {
        case .receipts: "receipt"
        case .documents: "doc.text"
        case .travel: "airplane"
        case .food: "fork.knife"
        case .notes: "note.text"
        case .photos: "photo"
        }
    }
}

/// The current model. Older shapes live in RecallMigration.swift.
typealias Memory = RecallSchemaV2.Memory

/// Version 2 syncs through CloudKit, which requires a default for every
/// attribute and forbids unique constraints.
enum RecallSchemaV2: VersionedSchema {
    static let versionIdentifier = Schema.Version(2, 0, 0)
    static var models: [any PersistentModel.Type] { [Memory.self] }

    @Model
    final class Memory {
        var id = UUID()
        var title = ""
        var notes = ""
        var tags: [String] = []
        var extractedText = ""
        var categoryRaw = MemoryCategory.photos.rawValue
        var createdAt = Date.now
        var isFavorite = false
        @Attribute(.externalStorage) var imageData = Data()
        @Attribute(.externalStorage) var thumbnailData = Data()

        var category: MemoryCategory {
            get { MemoryCategory(rawValue: categoryRaw) ?? .photos }
            set { categoryRaw = newValue.rawValue }
        }

        init(title: String, notes: String = "", tags: [String] = [], extractedText: String = "",
             category: MemoryCategory, imageData: Data, thumbnailData: Data,
             createdAt: Date = .now, isFavorite: Bool = false) {
            self.id = UUID()
            self.title = title
            self.notes = notes
            self.tags = tags
            self.extractedText = extractedText
            self.categoryRaw = category.rawValue
            self.imageData = imageData
            self.thumbnailData = thumbnailData
            self.createdAt = createdAt
            self.isFavorite = isFavorite
        }
    }
}

struct MemoryDraft {
    var title: String
    var notes: String
    var tags: String
    var category: MemoryCategory
    var text: String

    init(_ memory: Memory) {
        title = memory.title
        notes = memory.notes
        tags = memory.tags.joined(separator: ", ")
        category = memory.category
        text = memory.extractedText
    }

    var cleanTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var cleanTags: [String] {
        var seen = Set<String>()
        return tags.split(separator: ",").compactMap { part in
            let tag = part.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !tag.isEmpty, seen.insert(tag.lowercased()).inserted else { return nil }
            return tag
        }
    }
}
