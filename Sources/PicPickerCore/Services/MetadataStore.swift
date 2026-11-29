import Foundation

/// Per-folder persisted culling metadata catalog stored alongside photos in `.picpicker.json`.
public struct FolderCatalog: Codable, Sendable {
    public var version: Int
    public var photos: [String: PhotoMetadata]
    public var updatedAt: Date

    public init(
        version: Int = 1,
        photos: [String: PhotoMetadata] = [:],
        updatedAt: Date = Date()
    ) {
        self.version = version
        self.photos = photos
        self.updatedAt = updatedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 1
        self.photos = try container.decodeIfPresent([String: PhotoMetadata].self, forKey: .photos) ?? [:]
        self.updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }
}

/// Atomic JSON persistence for per-folder catalogs, global tags, and application settings.
public enum MetadataStore {
    public static let catalogFileName = ".picpicker.json"
    private static let tagsFileName = "tags.json"
    private static let settingsFileName = "settings.json"

    public static var defaultAppSupportDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library", isDirectory: true)
                .appendingPathComponent("Application Support", isDirectory: true)
        return base.appendingPathComponent("PicPicker", isDirectory: true)
    }

    // MARK: - Folder Catalog

    public static func loadCatalog(for folderURL: URL) -> FolderCatalog {
        let fileURL = folderURL.appendingPathComponent(catalogFileName, isDirectory: false)
        guard let data = try? Data(contentsOf: fileURL) else {
            return FolderCatalog()
        }
        return (try? makeDecoder().decode(FolderCatalog.self, from: data)) ?? FolderCatalog()
    }

    public static func saveCatalog(_ catalog: FolderCatalog, for folderURL: URL) throws {
        var updated = catalog
        updated.updatedAt = Date()
        let fileURL = folderURL.appendingPathComponent(catalogFileName, isDirectory: false)
        try writeJSON(updated, to: fileURL)
    }

    // MARK: - Global Tags

    public static func loadGlobalTags(from directory: URL? = nil) -> [PhotoTag] {
        let dir = directory ?? defaultAppSupportDirectory
        let fileURL = dir.appendingPathComponent(tagsFileName, isDirectory: false)
        guard let data = try? Data(contentsOf: fileURL),
              let tags = try? makeDecoder().decode([PhotoTag].self, from: data) else {
            return PhotoTag.defaultTags
        }
        return tags
    }

    public static func saveGlobalTags(_ tags: [PhotoTag], to directory: URL? = nil) throws {
        let dir = directory ?? defaultAppSupportDirectory
        let fileURL = dir.appendingPathComponent(tagsFileName, isDirectory: false)
        try writeJSON(tags, to: fileURL)
    }

    // MARK: - App Settings

    public static func loadSettings(from directory: URL? = nil) -> AppSettings {
        let dir = directory ?? defaultAppSupportDirectory
        let fileURL = dir.appendingPathComponent(settingsFileName, isDirectory: false)
        guard let data = try? Data(contentsOf: fileURL),
              let settings = try? makeDecoder().decode(AppSettings.self, from: data) else {
            return AppSettings()
        }
        return settings
    }

    public static func saveSettings(_ settings: AppSettings, to directory: URL? = nil) throws {
        let dir = directory ?? defaultAppSupportDirectory
        let fileURL = dir.appendingPathComponent(settingsFileName, isDirectory: false)
        try writeJSON(settings, to: fileURL)
    }

    // MARK: - Helpers

    private static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    private static func writeJSON<T: Encodable>(_ value: T, to fileURL: URL) throws {
        let parent = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        let data = try makeEncoder().encode(value)
        try data.write(to: fileURL, options: .atomic)
    }
}
