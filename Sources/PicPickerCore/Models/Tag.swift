import Foundation

/// Logical grouping for user-defined and built-in photo tags.
public enum TagCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case scene
    case person
    case custom

    public var id: String { rawValue }

    public var localizationKey: String {
        switch self {
        case .scene:
            return "tag.category.scene"
        case .person:
            return "tag.category.person"
        case .custom:
            return "tag.category.custom"
        }
    }
}

/// A label that can be attached to photos, optionally bound to a single-key shortcut.
public struct PhotoTag: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public var name: String
    public var category: TagCategory
    public var colorHex: String
    public var shortcutKey: String?

    public init(
        id: UUID = UUID(),
        name: String,
        category: TagCategory = .custom,
        colorHex: String = "#0A84FF",
        shortcutKey: String? = nil
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.colorHex = colorHex
        self.shortcutKey = shortcutKey
    }

    /// Default preset tags with deterministic UUIDs so built-in tags remain stable across launches.
    public static var defaultTags: [PhotoTag] {
        [
            // Scene tags
            PhotoTag(
                id: UUID(uuid: (0x50, 0x49, 0x43, 0x50, 0x00, 0x01, 0x40, 0x00, 0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01)),
                name: "Landscape",
                category: .scene,
                colorHex: "#34C759",
                shortcutKey: "l"
            ),
            PhotoTag(
                id: UUID(uuid: (0x50, 0x49, 0x43, 0x50, 0x00, 0x01, 0x40, 0x00, 0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x02)),
                name: "Portrait",
                category: .scene,
                colorHex: "#FF9F0A",
                shortcutKey: "p"
            ),
            PhotoTag(
                id: UUID(uuid: (0x50, 0x49, 0x43, 0x50, 0x00, 0x01, 0x40, 0x00, 0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x03)),
                name: "Street",
                category: .scene,
                colorHex: "#64D2FF",
                shortcutKey: "t"
            ),
            PhotoTag(
                id: UUID(uuid: (0x50, 0x49, 0x43, 0x50, 0x00, 0x01, 0x40, 0x00, 0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x04)),
                name: "Food",
                category: .scene,
                colorHex: "#FF6B6B",
                shortcutKey: "d"
            ),
            PhotoTag(
                id: UUID(uuid: (0x50, 0x49, 0x43, 0x50, 0x00, 0x01, 0x40, 0x00, 0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x05)),
                name: "Architecture",
                category: .scene,
                colorHex: "#BF5AF2",
                shortcutKey: "h"
            ),
            PhotoTag(
                id: UUID(uuid: (0x50, 0x49, 0x43, 0x50, 0x00, 0x01, 0x40, 0x00, 0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x06)),
                name: "Night",
                category: .scene,
                colorHex: "#5E5CE6",
                shortcutKey: "n"
            ),
            // People sample tags
            PhotoTag(
                id: UUID(uuid: (0x50, 0x49, 0x43, 0x50, 0x00, 0x02, 0x40, 0x00, 0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01)),
                name: "Person A",
                category: .person,
                colorHex: "#0A84FF",
                shortcutKey: "a"
            ),
            PhotoTag(
                id: UUID(uuid: (0x50, 0x49, 0x43, 0x50, 0x00, 0x02, 0x40, 0x00, 0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x02)),
                name: "Person B",
                category: .person,
                colorHex: "#FF375F",
                shortcutKey: "s"
            ),
        ]
    }
}
