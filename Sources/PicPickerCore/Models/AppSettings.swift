import Foundation

/// Supported UI language override options.
public enum AppLanguage: String, Codable, CaseIterable, Identifiable, Sendable {
    case system
    case english
    case simplifiedChinese

    public var id: String { rawValue }
}

/// Supported UI appearance / color scheme options.
public enum AppAppearance: String, Codable, CaseIterable, Identifiable, Sendable {
    case system
    case light
    case dark

    public var id: String { rawValue }
}

/// User preferences persisted across application sessions.
public struct AppSettings: Codable, Equatable, Sendable {
    public var language: AppLanguage
    public var appearance: AppAppearance
    public var pairRAWWithJPEG: Bool
    public var thumbnailCacheLimitMB: Int
    public var previewCacheLimitMB: Int
    public var scanSubfolders: Bool
    public var autoAdvanceAfterRate: Bool
    public var autoAdvanceAfterReject: Bool
    public var showMemoryInStatusBar: Bool
    public var thumbnailSize: Double
    public var recentFolders: [String]
    public var readEmbeddedStarsOnOpen: Bool

    public init(
        language: AppLanguage = .system,
        thumbnailCacheLimitMB: Int = 80,
        previewCacheLimitMB: Int = 150,
        scanSubfolders: Bool = false,
        autoAdvanceAfterRate: Bool = false,
        autoAdvanceAfterReject: Bool = true,
        showMemoryInStatusBar: Bool = true,
        thumbnailSize: Double = 180,
        recentFolders: [String] = [],
        appearance: AppAppearance = .system,
        pairRAWWithJPEG: Bool = true,
        readEmbeddedStarsOnOpen: Bool = true
    ) {
        self.language = language
        self.appearance = appearance
        self.pairRAWWithJPEG = pairRAWWithJPEG
        self.thumbnailCacheLimitMB = thumbnailCacheLimitMB
        self.previewCacheLimitMB = previewCacheLimitMB
        self.scanSubfolders = scanSubfolders
        self.autoAdvanceAfterRate = autoAdvanceAfterRate
        self.autoAdvanceAfterReject = autoAdvanceAfterReject
        self.showMemoryInStatusBar = showMemoryInStatusBar
        self.thumbnailSize = thumbnailSize
        self.recentFolders = recentFolders
        self.readEmbeddedStarsOnOpen = readEmbeddedStarsOnOpen
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.language = try container.decodeIfPresent(AppLanguage.self, forKey: .language) ?? .system
        self.appearance = try container.decodeIfPresent(AppAppearance.self, forKey: .appearance) ?? .system
        self.pairRAWWithJPEG = try container.decodeIfPresent(Bool.self, forKey: .pairRAWWithJPEG) ?? true
        self.thumbnailCacheLimitMB = try container.decodeIfPresent(Int.self, forKey: .thumbnailCacheLimitMB) ?? 80
        self.previewCacheLimitMB = try container.decodeIfPresent(Int.self, forKey: .previewCacheLimitMB) ?? 150
        self.scanSubfolders = try container.decodeIfPresent(Bool.self, forKey: .scanSubfolders) ?? false
        self.autoAdvanceAfterRate = try container.decodeIfPresent(Bool.self, forKey: .autoAdvanceAfterRate) ?? false
        self.autoAdvanceAfterReject = try container.decodeIfPresent(Bool.self, forKey: .autoAdvanceAfterReject) ?? true
        self.showMemoryInStatusBar = try container.decodeIfPresent(Bool.self, forKey: .showMemoryInStatusBar) ?? true
        self.thumbnailSize = try container.decodeIfPresent(Double.self, forKey: .thumbnailSize) ?? 180
        self.recentFolders = try container.decodeIfPresent([String].self, forKey: .recentFolders) ?? []
        self.readEmbeddedStarsOnOpen = try container.decodeIfPresent(Bool.self, forKey: .readEmbeddedStarsOnOpen) ?? true
    }
}
