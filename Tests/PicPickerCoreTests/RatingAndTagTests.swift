import Foundation
import XCTest
@testable import PicPickerCore

@MainActor
final class RatingAndTagTests: XCTestCase {
    private var tempSettingsDir: URL!

    override func setUp() async throws {
        tempSettingsDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PicPicker-RatingAndTagTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempSettingsDir, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        if let dir = tempSettingsDir {
            try? FileManager.default.removeItem(at: dir)
        }
        tempSettingsDir = nil
    }

    // MARK: - Helpers

    private func makeStore(photoCount: Int = 2) -> LibraryStore {
        let store = LibraryStore(
            imagePipeline: ImagePipeline(thumbnailCacheLimitMB: 8, previewCacheLimitMB: 16),
            l10n: LocalizationManager(language: .english),
            settingsDirectory: tempSettingsDir
        )
        store.settings.autoAdvanceAfterRate = false
        store.settings.autoAdvanceAfterReject = false
        store.allPhotos = (1...photoCount).map { index in
            let name = "IMG_\(index).jpg"
            return PhotoItem(
                id: name,
                url: tempSettingsDir.appendingPathComponent(name),
                fileName: name,
                relativePath: name,
                fileExtension: "jpg",
                fileSize: Int64(index * 1024)
            )
        }
        store.selectedPhotoID = store.allPhotos.first?.id
        return store
    }

    // MARK: - Star Rating Tests

    func testStarRatingIsExclusive() {
        let store = makeStore()

        store.toggleRating(1)
        XCTAssertEqual(store.selectedPhoto?.rating, 1)
        XCTAssertEqual(store.countForRating(1), 1)
        XCTAssertEqual(store.countForRating(3), 0)

        store.toggleRating(3)
        XCTAssertEqual(store.selectedPhoto?.rating, 3)
        XCTAssertEqual(store.countForRating(1), 0)
        XCTAssertEqual(store.countForRating(3), 1)

        store.toggleRating(5)
        XCTAssertEqual(store.selectedPhoto?.rating, 5)
        XCTAssertEqual(store.countForRating(3), 0)
        XCTAssertEqual(store.countForRating(5), 1)
    }

    func testRepeatToClearResetsRatingToZero() {
        let store = makeStore()

        store.toggleRating(1)
        XCTAssertEqual(store.selectedPhoto?.rating, 1)

        // Pressing 1 again when already 1★ resets to 0
        store.toggleRating(1)
        XCTAssertEqual(store.selectedPhoto?.rating, 0)
        XCTAssertEqual(store.selectedPhoto?.isRated, false)
    }

    func testToggleRatingZeroAlwaysClearsRating() {
        let store = makeStore()

        store.toggleRating(4)
        XCTAssertEqual(store.selectedPhoto?.rating, 4)

        store.toggleRating(0)
        XCTAssertEqual(store.selectedPhoto?.rating, 0)

        // Calling 0 again on an already-unrated photo remains 0
        store.toggleRating(0)
        XCTAssertEqual(store.selectedPhoto?.rating, 0)
    }

    func testRatingRejectedPhotoAutomaticallyUnrejectsIt() {
        let store = makeStore()

        store.toggleReject()
        XCTAssertEqual(store.selectedPhoto?.isRejected, true)

        store.toggleRating(3)
        XCTAssertEqual(store.selectedPhoto?.rating, 3)
        XCTAssertEqual(store.selectedPhoto?.isRejected, false)
    }

    func testPromoteAndDemoteClampBetweenZeroAndFive() {
        let store = makeStore()

        // Demoting at 0 stays at 0
        store.demoteRating()
        XCTAssertEqual(store.selectedPhoto?.rating, 0)

        // Promote step by step past 5 clamps at 5
        for expected in 1...5 {
            store.promoteRating()
            XCTAssertEqual(store.selectedPhoto?.rating, expected)
        }
        store.promoteRating()
        XCTAssertEqual(store.selectedPhoto?.rating, 5)

        // Demote step by step past 0 clamps at 0
        for expected in (0...4).reversed() {
            store.demoteRating()
            XCTAssertEqual(store.selectedPhoto?.rating, expected)
        }
        store.demoteRating()
        XCTAssertEqual(store.selectedPhoto?.rating, 0)
    }

    // MARK: - Tagging & Custom Shortcuts

    func testMultiTagAssignmentAndIndividualToggleRemoval() throws {
        let store = makeStore()
        let landscape = try XCTUnwrap(store.tags.first(where: { $0.name == "Landscape" }))
        let personA = try XCTUnwrap(store.tags.first(where: { $0.name == "Person A" }))
        let personB = try XCTUnwrap(store.tags.first(where: { $0.name == "Person B" }))

        store.toggleTag(landscape.id)
        store.toggleTag(personA.id)
        store.toggleTag(personB.id)

        XCTAssertEqual(store.selectedPhoto?.tagIDs, Set([landscape.id, personA.id, personB.id]))

        // Toggling Person A removes only Person A
        store.toggleTag(personA.id)
        XCTAssertEqual(store.selectedPhoto?.tagIDs, Set([landscape.id, personB.id]))
        XCTAssertFalse(store.selectedPhoto?.tagIDs.contains(personA.id) ?? true)
    }

    func testCustomTagShortcutDispatchAndIgnoresUnmappedKeys() throws {
        let store = makeStore()
        let personA = try XCTUnwrap(store.tags.first(where: { $0.shortcutKey == "a" }))

        XCTAssertTrue(store.handleCustomTagShortcut("a"))
        XCTAssertTrue(store.selectedPhoto?.tagIDs.contains(personA.id) ?? false)

        // Uppercase / whitespace input is normalized and toggles tag back off
        XCTAssertTrue(store.handleCustomTagShortcut(" A "))
        XCTAssertFalse(store.selectedPhoto?.tagIDs.contains(personA.id) ?? true)

        // Unmapped key returns false and leaves tags untouched
        XCTAssertFalse(store.handleCustomTagShortcut("q"))
        XCTAssertTrue(store.selectedPhoto?.tagIDs.isEmpty ?? false)
    }

    // MARK: - Undo / Redo

    func testUndoAndRedoRestoreRatingRejectAndTagState() throws {
        let store = makeStore()
        let landscape = try XCTUnwrap(store.tags.first(where: { $0.name == "Landscape" }))

        XCTAssertFalse(store.canUndo)
        XCTAssertFalse(store.canRedo)

        // Step 1: set rating to 4★
        store.toggleRating(4)
        // Step 2: add Landscape tag
        store.toggleTag(landscape.id)
        // Step 3: mark as rejected
        store.toggleReject()

        XCTAssertEqual(store.selectedPhoto?.rating, 4)
        XCTAssertEqual(store.selectedPhoto?.tagIDs, Set([landscape.id]))
        XCTAssertEqual(store.selectedPhoto?.isRejected, true)
        XCTAssertTrue(store.canUndo)

        // Undo reject
        store.undo()
        XCTAssertEqual(store.selectedPhoto?.isRejected, false)
        XCTAssertEqual(store.selectedPhoto?.tagIDs, Set([landscape.id]))
        XCTAssertEqual(store.selectedPhoto?.rating, 4)
        XCTAssertTrue(store.canRedo)

        // Undo tag
        store.undo()
        XCTAssertEqual(store.selectedPhoto?.tagIDs, Set())
        XCTAssertEqual(store.selectedPhoto?.rating, 4)

        // Undo rating
        store.undo()
        XCTAssertEqual(store.selectedPhoto?.rating, 0)
        XCTAssertFalse(store.canUndo)

        // Redo all three steps
        store.redo()
        XCTAssertEqual(store.selectedPhoto?.rating, 4)

        store.redo()
        XCTAssertEqual(store.selectedPhoto?.tagIDs, Set([landscape.id]))

        store.redo()
        XCTAssertEqual(store.selectedPhoto?.isRejected, true)
        XCTAssertFalse(store.canRedo)
    }

    func testFilterChangeFromLoupeReturnsToGridAndReconcilesSelection() {
        let store = makeStore(photoCount: 3)
        store.selectPhoto(id: store.allPhotos[0].id)
        store.toggleRating(5)
        store.toggleReject(for: store.allPhotos[2].id)
        store.viewMode = .loupe
        store.loupeZoomScale = 2.5

        // User clicks Rejected in sidebar while viewing a 5-star photo in Loupe
        store.filter.ratingMode = .any
        store.filter.rejectMode = .onlyRejected
        store.handleFilterChanged(switchToGrid: true)

        XCTAssertEqual(store.viewMode, .grid)
        XCTAssertEqual(store.loupeZoomScale, 1.0)
        XCTAssertEqual(store.selectedPhotoID, store.allPhotos[2].id)
    }
}
