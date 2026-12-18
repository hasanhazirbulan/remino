import CoreTransferable
import Foundation
import SwiftData
import UniformTypeIdentifiers

/// Reads stored images in a background context, so large files never load on the main actor.
enum MemoryFiles {
    static func imageData(for id: UUID, in container: ModelContainer) async -> Data? {
        await Task.detached(priority: .userInitiated) { () -> Data? in
            let context = ModelContext(container)
            var descriptor = FetchDescriptor<Memory>(predicate: #Predicate { $0.id == id })
            descriptor.fetchLimit = 1
            return try? context.fetch(descriptor).first?.imageData
        }.value
    }

    /// A name that is safe in Files and on other systems, without path separators or control characters.
    static func fileName(for title: String) -> String {
        let forbidden = CharacterSet(charactersIn: "/\\:?*\"<>|").union(.controlCharacters).union(.newlines)
        let cleaned = title.components(separatedBy: forbidden).joined(separator: " ")
            .split(separator: " ").joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        let short = String(cleaned.prefix(60)).trimmingCharacters(in: .whitespaces)
        return short.isEmpty ? String(localized: "Untitled Memory") : short
    }
}

/// A memory's image for the share sheet. The JPEG is read only when the person picks a destination.
struct SharedMemoryImage: Transferable {
    let id: UUID
    let title: String
    let container: ModelContainer

    enum ShareError: Error { case missingImage }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .jpeg) { item in
            guard let data = await MemoryFiles.imageData(for: item.id, in: item.container) else {
                throw ShareError.missingImage
            }
            return data
        }
        .suggestedFileName { MemoryFiles.fileName(for: $0.title) + ".jpg" }
    }
}

/// Writes the whole library to a folder: one JPEG per memory and a memories.json index.
enum LibraryExporter {
    struct Record: Codable, Equatable {
        let title: String
        let notes: String
        let tags: [String]
        let collection: String
        let createdAt: Date
        let isFavorite: Bool
        let recognizedText: String
        let image: String
    }

    /// Reads memories in batches and writes each image straight to disk, so memory use stays flat
    /// for large libraries. Call it off the main actor.
    static func export(from container: ModelContainer, into parent: URL = FileManager.default.temporaryDirectory,
                       date: Date = .now) throws -> URL {
        let day = date.formatted(.iso8601.year().month().day())
        let folder = parent.appendingPathComponent("Remino \(day)", isDirectory: true)
        let files = FileManager.default
        if files.fileExists(atPath: folder.path) { try files.removeItem(at: folder) }
        try files.createDirectory(at: folder, withIntermediateDirectories: true)

        let context = ModelContext(container)
        var records: [Record] = []
        var usedNames = Set<String>()
        let newestLast = FetchDescriptor<Memory>(sortBy: [SortDescriptor(\.createdAt)])
        try context.enumerate(newestLast, batchSize: 25) { memory in
            let base = MemoryFiles.fileName(for: memory.title)
            var name = base + ".jpg"
            var copy = 2
            while !usedNames.insert(name.lowercased()).inserted {
                name = "\(base) \(copy).jpg"
                copy += 1
            }
            try memory.imageData.write(to: folder.appendingPathComponent(name), options: .atomic)
            records.append(Record(title: memory.title, notes: memory.notes, tags: memory.tags,
                                  collection: memory.categoryRaw, createdAt: memory.createdAt,
                                  isFavorite: memory.isFavorite, recognizedText: memory.extractedText,
                                  image: name))
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(records).write(to: folder.appendingPathComponent("memories.json"), options: .atomic)
        return folder
    }
}
