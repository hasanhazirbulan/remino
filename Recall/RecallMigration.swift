import Foundation
import SwiftData

/// Opens the library and migrates stores written by earlier versions.
enum RecallStore {
    static let schema = Schema(versionedSchema: RecallSchemaV2.self)

    /// On-disk stores sync with the first iCloud container in the app's
    /// entitlements and stay local when there is none or no iCloud account.
    static func make(inMemory: Bool = false) throws -> ModelContainer {
        let configuration = inMemory
            ? ModelConfiguration("Recall", schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            : ModelConfiguration("Recall", schema: schema, cloudKitDatabase: .automatic)
        return try open(configuration)
    }

    static func open(_ configuration: ModelConfiguration) throws -> ModelContainer {
        try ModelContainer(for: schema, migrationPlan: RecallMigrationPlan.self, configurations: configuration)
    }
}

/// To change the model: freeze the current schema here as a new version,
/// copy it into a new VersionedSchema, point `Memory` at it, and add a stage.
/// Never edit a schema that has shipped.
enum RecallMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [RecallSchemaV1.self, RecallSchemaV2.self] }

    static var stages: [MigrationStage] {
        [.lightweight(fromVersion: RecallSchemaV1.self, toVersion: RecallSchemaV2.self)]
    }
}

/// The local-only model from before iCloud sync. Frozen: do not edit.
enum RecallSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] { [Memory.self] }

    @Model
    final class Memory {
        @Attribute(.unique) var id: UUID
        var title: String
        var notes: String
        var tags: [String]
        var extractedText: String
        var categoryRaw: String
        var createdAt: Date
        var isFavorite: Bool
        @Attribute(.externalStorage) var imageData: Data
        @Attribute(.externalStorage) var thumbnailData: Data

        init(title: String, categoryRaw: String, imageData: Data) {
            id = UUID()
            self.title = title
            notes = ""
            tags = []
            extractedText = ""
            self.categoryRaw = categoryRaw
            createdAt = .now
            isFavorite = false
            self.imageData = imageData
            thumbnailData = imageData
        }
    }
}
