import Foundation
import XCTest
@testable import PicPickerCore

final class ShortcutValidationTests: XCTestCase {
    func testNormalizeTrimsWhitespaceAndLowercases() {
        XCTAssertEqual(ShortcutValidator.normalize("  A \n"), "a")
        XCTAssertEqual(ShortcutValidator.normalize("Z"), "z")
        XCTAssertNil(ShortcutValidator.normalize(nil))
        XCTAssertNil(ShortcutValidator.normalize(""))
        XCTAssertNil(ShortcutValidator.normalize("   \t\n "))
    }

    func testEmptyAndNilReturnEmpty() {
        XCTAssertEqual(
            ShortcutValidator.validate(nil, forTagID: nil, existingTags: []),
            .empty
        )
        XCTAssertEqual(
            ShortcutValidator.validate("", forTagID: nil, existingTags: []),
            .empty
        )
        XCTAssertEqual(
            ShortcutValidator.validate("   ", forTagID: nil, existingTags: []),
            .empty
        )
    }

    func testMultiCharacterStringsAndSymbolsReturnInvalidCharacter() {
        let invalidInputs = ["ab", "12", "@", "#", "!", "$", "中", "😀"]
        for input in invalidInputs {
            XCTAssertEqual(
                ShortcutValidator.validate(input, forTagID: nil, existingTags: []),
                .invalidCharacter,
                "Expected .invalidCharacter for input: \(input)"
            )
        }
    }

    func testAllGlobalReservedKeysAreRegisteredAndRejected() {
        let letterReservedKeys = ["x", "g", "e", "c", "z", "f"]
        let nonLetterReservedKeys = ["0", "1", "2", "3", "4", "5", "?", "[", "]", "-", "=", "+"]

        for key in letterReservedKeys + nonLetterReservedKeys {
            XCTAssertNotNil(
                ReservedShortcuts.globalKeys[key],
                "Expected '\(key)' to be registered in ReservedShortcuts.globalKeys"
            )
        }

        for key in letterReservedKeys {
            let result = ShortcutValidator.validate(key, forTagID: nil, existingTags: [])
            guard case .reservedByGlobal(let descriptionKey) = result else {
                XCTFail("Expected .reservedByGlobal for '\(key)', got \(result)")
                continue
            }
            XCTAssertEqual(descriptionKey, ReservedShortcuts.globalKeys[key])
        }

        for key in nonLetterReservedKeys {
            let result = ShortcutValidator.validate(key, forTagID: nil, existingTags: [])
            // Non-letter global keys are rejected by the single a...z constraint before global lookup
            XCTAssertNotEqual(result, .valid, "Global key '\(key)' must never validate as .valid")
            XCTAssertEqual(result, .invalidCharacter)
        }
    }

    func testTagConflictDetectionAndSelfEditAllowance() {
        let landscape = PhotoTag(name: "Landscape", category: .scene, colorHex: "#34C759", shortcutKey: "l")
        let personA = PhotoTag(name: "Person A", category: .person, colorHex: "#0A84FF", shortcutKey: "a")
        let existing = [landscape, personA]

        // Assigning an already-used key to a brand new tag conflicts
        XCTAssertEqual(
            ShortcutValidator.validate("L", forTagID: nil, existingTags: existing),
            .conflictWithTag(tagName: "Landscape")
        )

        // Assigning an already-used key to a different tag conflicts
        XCTAssertEqual(
            ShortcutValidator.validate("l", forTagID: personA.id, existingTags: existing),
            .conflictWithTag(tagName: "Landscape")
        )

        // Keeping the same key on the same tag is valid
        XCTAssertEqual(
            ShortcutValidator.validate("l", forTagID: landscape.id, existingTags: existing),
            .valid
        )

        // Assigning an unused, non-reserved letter is valid
        XCTAssertEqual(
            ShortcutValidator.validate("k", forTagID: nil, existingTags: existing),
            .valid
        )
    }
}
