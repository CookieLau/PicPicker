import Foundation
import XCTest
@testable import PicPickerCore

final class MetadataStoreAndScannerTests: XCTestCase {
    private var tempRoot: URL!
    private var sampleFolder: URL!
    private var settingsDir: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        let fm = FileManager.default
        tempRoot = fm.temporaryDirectory
            .appendingPathComponent("PicPicker-ScannerAndStoreTests-\(UUID().uuidString)", isDirectory: true)
        sampleFolder = tempRoot.appendingPathComponent("Photos", isDirectory: true)
        settingsDir = tempRoot.appendingPathComponent("Settings", isDirectory: true)

        try fm.createDirectory(at: sampleFolder, withIntermediateDirectories: true)
        try fm.createDirectory(at: settingsDir, withIntermediateDirectories: true)

        // Top-level files
        try Data(repeating: 0x11, count: 120).write(to: sampleFolder.appendingPathComponent("photo1.jpg"))
        try Data(repeating: 0x22, count: 240).write(to: sampleFolder.appendingPathComponent("photo2.heic"))
        try Data(repeating: 0x33, count: 500).write(to: sampleFolder.appendingPathComponent("raw_shot.arw"))
        try Data("ignore me".utf8).write(to: sampleFolder.appendingPathComponent("notes.txt"))
        try Data([0x00, 0x01]).write(to: sampleFolder.appendingPathComponent(".DS_Store"))

        // Subfolder with nested PNG
        let subfolder = sampleFolder.appendingPathComponent("Subfolder", isDirectory: true)
        try fm.createDirectory(at: subfolder, withIntermediateDirectories: true)
        try Data(repeating: 0x44, count: 360).write(to: subfolder.appendingPathComponent("nested.png"))
    }

    override func tearDownWithError() throws {
        if let root = tempRoot {
            try? FileManager.default.removeItem(at: root)
        }
        tempRoot = nil
        sampleFolder = nil
        settingsDir = nil
        try super.tearDownWithError()
    }

    // MARK: - FolderScanner Tests

    func testFolderScannerTopLevelOnlyIgnoresUnsupportedAndHiddenFiles() async throws {
        let items = try await FolderScanner.scan(folderURL: sampleFolder, includeSubfolders: false)
        let names = Set(items.map(\.fileName))

        XCTAssertEqual(names, Set(["photo1.jpg", "photo2.heic", "raw_shot.arw"]))
        XCTAssertFalse(names.contains("notes.txt"))
        XCTAssertFalse(names.contains(".DS_Store"))
        XCTAssertFalse(names.contains("nested.png"))

        let rawItem = try XCTUnwrap(items.first(where: { $0.fileName == "raw_shot.arw" }))
        XCTAssertTrue(rawItem.isRAW)

        let jpgItem = try XCTUnwrap(items.first(where: { $0.fileName == "photo1.jpg" }))
        XCTAssertFalse(jpgItem.isRAW)
    }

    func testFolderScannerIncludeSubfoldersFindsNestedImages() async throws {
        let items = try await FolderScanner.scan(folderURL: sampleFolder, includeSubfolders: true)
        let relativePaths = Set(items.map(\.relativePath))

        XCTAssertEqual(
            relativePaths,
            Set(["photo1.jpg", "photo2.heic", "raw_shot.arw", "Subfolder/nested.png"])
        )
    }

    // MARK: - MetadataStore Tests

    func testMetadataStoreCatalogRoundTrip() throws {
        let tagA = UUID()
        let tagB = UUID()

        let catalog = FolderCatalog(
            version: 1,
            photos: [
                "photo1.jpg": PhotoMetadata(rating: 5, isRejected: false, tagIDs: [tagA, tagB]),
                "raw_shot.arw": PhotoMetadata(rating: 0, isRejected: true, tagIDs: [tagB]),
            ]
        )

        try MetadataStore.saveCatalog(catalog, for: sampleFolder)

        let catalogURL = sampleFolder.appendingPathComponent(MetadataStore.catalogFileName)
        XCTAssertTrue(FileManager.default.fileExists(atPath: catalogURL.path))

        let loaded = MetadataStore.loadCatalog(for: sampleFolder)
        XCTAssertEqual(loaded.version, 1)
        XCTAssertEqual(loaded.photos["photo1.jpg"]?.rating, 5)
        XCTAssertEqual(loaded.photos["photo1.jpg"]?.isRejected, false)
        XCTAssertEqual(loaded.photos["photo1.jpg"]?.tagIDs, Set([tagA, tagB]))
        XCTAssertEqual(loaded.photos["raw_shot.arw"]?.rating, 0)
        XCTAssertEqual(loaded.photos["raw_shot.arw"]?.isRejected, true)
        XCTAssertEqual(loaded.photos["raw_shot.arw"]?.tagIDs, Set([tagB]))
    }

    func testMetadataStoreGlobalTagsAndSettingsRoundTrip() throws {
        let customTags = [
            PhotoTag(name: "Landscape", category: .scene, colorHex: "#34C759", shortcutKey: "l"),
            PhotoTag(name: "Alice", category: .person, colorHex: "#0A84FF", shortcutKey: "a"),
        ]
        try MetadataStore.saveGlobalTags(customTags, to: settingsDir)
        let loadedTags = MetadataStore.loadGlobalTags(from: settingsDir)
        XCTAssertEqual(loadedTags, customTags)

        let customSettings = AppSettings(
            language: .simplifiedChinese,
            thumbnailCacheLimitMB: 64,
            previewCacheLimitMB: 128,
            scanSubfolders: true,
            autoAdvanceAfterRate: true,
            autoAdvanceAfterReject: false,
            showMemoryInStatusBar: false,
            thumbnailSize: 220,
            recentFolders: ["/tmp/folderA", "/tmp/folderB"]
        )
        try MetadataStore.saveSettings(customSettings, to: settingsDir)
        let loadedSettings = MetadataStore.loadSettings(from: settingsDir)
        XCTAssertEqual(loadedSettings, customSettings)
    }

    // MARK: - TrashService Tests

    func testTrashServiceTotalSizeSumsFileSizesAccurately() {
        let photos = [
            PhotoItem(
                url: sampleFolder.appendingPathComponent("a.jpg"),
                fileName: "a.jpg",
                relativePath: "a.jpg",
                fileExtension: "jpg",
                fileSize: 1_024
            ),
            PhotoItem(
                url: sampleFolder.appendingPathComponent("b.jpg"),
                fileName: "b.jpg",
                relativePath: "b.jpg",
                fileExtension: "jpg",
                fileSize: 2_500
            ),
            PhotoItem(
                url: sampleFolder.appendingPathComponent("c.jpg"),
                fileName: "c.jpg",
                relativePath: "c.jpg",
                fileExtension: "jpg",
                fileSize: 0
            ),
        ]

        XCTAssertEqual(TrashService.totalSize(of: photos), 3_524)
        XCTAssertEqual(TrashService.totalSize(of: []), 0)
    }
}
