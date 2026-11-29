import Foundation

/// Registry of single-key shortcuts reserved for global application actions.
public enum ReservedShortcuts {
    /// Maps normalized single-character keys to their localization description keys.
    public static let globalKeys: [String: String] = [
        "0": "shortcut.global.clearRating",
        "1": "shortcut.global.rate1",
        "2": "shortcut.global.rate2",
        "3": "shortcut.global.rate3",
        "4": "shortcut.global.rate4",
        "5": "shortcut.global.rate5",
        "x": "shortcut.global.toggleReject",
        "g": "shortcut.global.gridView",
        "e": "shortcut.global.loupeView",
        "c": "shortcut.global.compareView",
        "z": "shortcut.global.toggleZoom",
        "f": "shortcut.global.toggleFilter",
        "j": "shortcut.global.clipping",
        "?": "shortcut.global.showHelp",
        "[": "shortcut.global.previousPhoto",
        "]": "shortcut.global.nextPhoto",
        "-": "shortcut.global.zoomOut",
        "=": "shortcut.global.zoomIn",
        "+": "shortcut.global.zoomIn",
        " ": "shortcut.global.quickPreview",
    ]
}

/// Result of validating a candidate shortcut key for a tag.
public enum ShortcutValidationResult: Equatable, Sendable {
    case valid
    case empty
    case invalidCharacter
    case reservedByGlobal(descriptionKey: String)
    case conflictWithTag(tagName: String)
}

/// Normalizes and validates single-key tag shortcuts against reserved keys and existing tags.
public enum ShortcutValidator {
    /// Trims whitespace/newlines, lowercases the input, and returns `nil` if empty.
    public static func normalize(_ input: String?) -> String? {
        guard let input else { return nil }
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Validates a candidate tag shortcut key.
    /// - Parameters:
    ///   - key: The raw shortcut string entered by the user.
    ///   - forTagID: The ID of the tag being edited, excluded from duplicate checks (`nil` for a new tag).
    ///   - existingTags: All currently configured tags.
    public static func validate(
        _ key: String?,
        forTagID: UUID?,
        existingTags: [PhotoTag]
    ) -> ShortcutValidationResult {
        guard let normalized = normalize(key) else {
            return .empty
        }

        // Require a single ASCII lowercase letter a...z.
        guard normalized.count == 1,
              normalized.unicodeScalars.count == 1,
              let scalar = normalized.unicodeScalars.first,
              scalar.value >= 97 && scalar.value <= 122
        else {
            return .invalidCharacter
        }

        if let descriptionKey = ReservedShortcuts.globalKeys[normalized] {
            return .reservedByGlobal(descriptionKey: descriptionKey)
        }

        if let conflictingTag = existingTags.first(where: { tag in
            if let forTagID, tag.id == forTagID {
                return false
            }
            return normalize(tag.shortcutKey) == normalized
        }) {
            return .conflictWithTag(tagName: conflictingTag.name)
        }

        return .valid
    }
}
