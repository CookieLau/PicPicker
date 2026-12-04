import Foundation
import XCTest
@testable import PicPickerCore

final class PairingAndExportTests: XCTestCase {
    private var tempRoot: URL!
    private var sampleFolder: URL!
    private var exportDest: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        let fm = FileManager.default
        tempRoot = fm.temporaryDirectory
            .appendingPathComponent("PicPicker-PairingAndExportTests-\(UUID().uuidString)", isDirectory: true)
        sampleFolder = tempRoot.appendingPathComponent("Photos", isDirectory: true)
        exportDest = tempRoot.appendingPathComponent("Export", isDirectory: true)

        try fm.createDirectory(at: sampleFolder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let root = tempRoot {
            try? FileManager.default.removeItem(at: root)
        }
        tempRoot = nil
        sampleFolder = nil
        exportDest = nil
        try super.tearDownWithError()
    }

    // MARK: - RAW+JPEG Pairing Tests

    func testFolderScannerPairsSameFolderRAWAndJPEGButNotAcrossSubfolders() async throws {
        let jpgData = Data(repeating: 0xAA, count: 1_200)
        let rawData = Data(repeating: 0xBB, count: 4_800)
        let subJpgData = Data(repeating: 0xCC, count: 900)
        let otherSubRawData = Data(repeating: 0xDD, count: 3_600)

        try jpgData.write(to: sampleFolder.appendingPathComponent("IMG_0001.JPG"))
        try rawData.write(to: sampleFolder.appendingPathComponent("IMG_0001.ARW"))

        // Same stem in two different subfolders — must NOT pair across subfolders.
        let subA = sampleFolder.appendingPathComponent("SubA", isDirectory: true)
        let subB = sampleFolder.appendingPathComponent("SubB", isDirectory: true)
        try FileManager.default.createDirectory(at: subA, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: subB, withIntermediateDirectories: true)
        try subJpgData.write(to: subA.appendingPathComponent("IMG_0002.JPG"))
        try otherSubRawData.write(to: subB.appendingPathComponent("IMG_0002.ARW"))

        let items = try await FolderScanner.scan(
            folderURL: sampleFolder,
            includeSubfolders: true,
            pairRAWWithJPEG: true
        )

        // Expected: 1 paired item at root + 2 unpaired items in SubA & SubB = 3 items total.
        XCTAssertEqual(items.count, 3)

        let paired = try XCTUnwrap(items.first(where: { $0.relativePath == "IMG_0001.JPG" }))
        XCTAssertTrue(paired.isRAWPaired)
        XCTAssertEqual(paired.badgeLabel, "RAW+JPG")
        XCTAssertEqual(paired.allURLs.count, 2)
        XCTAssertEqual(paired.pairedRAWRelativePath, "IMG_0001.ARW")
        XCTAssertEqual(paired.pairedRAWFileExtension, "arw")
        XCTAssertEqual(paired.fileSize, Int64(jpgData.count))
        XCTAssertEqual(paired.pairedRAWFileSize, Int64(rawData.count))
        XCTAssertEqual(paired.totalFileSize, Int64(jpgData.count + rawData.count))

        let subAItem = try XCTUnwrap(items.first(where: { $0.relativePath == "SubA/IMG_0002.JPG" }))
        XCTAssertFalse(subAItem.isRAWPaired)
        XCTAssertEqual(subAItem.allURLs.count, 1)
        XCTAssertNil(subAItem.badgeLabel)

        let subBItem = try XCTUnwrap(items.first(where: { $0.relativePath == "SubB/IMG_0002.ARW" }))
        XCTAssertFalse(subBItem.isRAWPaired)
        XCTAssertTrue(subBItem.isRAW)
        XCTAssertEqual(subBItem.allURLs.count, 1)
        XCTAssertEqual(subBItem.badgeLabel, "ARW")
    }

    func testFolderScannerUnpairedModeKeepsRAWAndJPEGSeparate() async throws {
        try Data(repeating: 0x11, count: 1_000).write(to: sampleFolder.appendingPathComponent("IMG_0001.JPG"))
        try Data(repeating: 0x22, count: 5_000).write(to: sampleFolder.appendingPathComponent("IMG_0001.ARW"))

        let items = try await FolderScanner.scan(
            folderURL: sampleFolder,
            includeSubfolders: false,
            pairRAWWithJPEG: false
        )

        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(Set(items.map(\.fileName)), Set(["IMG_0001.JPG", "IMG_0001.ARW"]))
        for item in items {
            XCTAssertFalse(item.isRAWPaired)
            XCTAssertEqual(item.allURLs.count, 1)
        }
    }

    // MARK: - ExportService.resolveFiles Tests

    func testExportServiceResolveFilesAcrossAllModes() {
        let pairedPhoto = PhotoItem(
            url: sampleFolder.appendingPathComponent("paired.jpg"),
            fileName: "paired.jpg",
            relativePath: "paired.jpg",
            fileExtension: "jpg",
            fileSize: 1_000,
            isRAW: false,
            rating: 5,
            pairedRAWURL: sampleFolder.appendingPathComponent("paired.arw"),
            pairedRAWRelativePath: "paired.arw",
            pairedRAWFileExtension: "arw",
            pairedRAWFileSize: 4_000
        )

        let standaloneJPG = PhotoItem(
            url: sampleFolder.appendingPathComponent("only.jpg"),
            fileName: "only.jpg",
            relativePath: "only.jpg",
            fileExtension: "jpg",
            fileSize: 1_500,
            isRAW: false,
            rating: 4
        )

        let standaloneRAW = PhotoItem(
            url: sampleFolder.appendingPathComponent("only.nef"),
            fileName: "only.nef",
            relativePath: "only.nef",
            fileExtension: "nef",
            fileSize: 6_000,
            isRAW: true,
            rating: 3
        )

        let mix = [pairedPhoto, standaloneJPG, standaloneRAW]

        // .both -> paired.jpg, paired.arw, only.jpg, only.nef (4 files, 0 skipped)
        let bothPlan = ExportService.resolveFiles(for: mix, fileMode: .both)
        XCTAssertEqual(bothPlan.items.count, 4)
        XCTAssertEqual(bothPlan.skippedPhotos, 0)
        XCTAssertEqual(
            Set(bothPlan.items.map { $0.url.lastPathComponent }),
            Set(["paired.jpg", "paired.arw", "only.jpg", "only.nef"])
        )

        // .jpegOnly -> paired.jpg, only.jpg (2 files, 1 skipped: standaloneRAW)
        let jpegPlan = ExportService.resolveFiles(for: mix, fileMode: .jpegOnly)
        XCTAssertEqual(jpegPlan.items.count, 2)
        XCTAssertEqual(jpegPlan.skippedPhotos, 1)
        XCTAssertEqual(
            Set(jpegPlan.items.map { $0.url.lastPathComponent }),
            Set(["paired.jpg", "only.jpg"])
        )

        // .rawOnly -> paired.arw, only.nef (2 files, 1 skipped: standaloneJPG)
        let rawPlan = ExportService.resolveFiles(for: mix, fileMode: .rawOnly)
        XCTAssertEqual(rawPlan.items.count, 2)
        XCTAssertEqual(rawPlan.skippedPhotos, 1)
        XCTAssertEqual(
            Set(rawPlan.items.map { $0.url.lastPathComponent }),
            Set(["paired.arw", "only.nef"])
        )
    }

    // MARK: - ExportService.export Tests

    func testExportServiceCopyOrganizeByRatingAndCollisionResolution() async throws {
        let fm = FileManager.default
        let dirA = sampleFolder.appendingPathComponent("SetA", isDirectory: true)
        let dirB = sampleFolder.appendingPathComponent("SetB", isDirectory: true)
        try fm.createDirectory(at: dirA, withIntermediateDirectories: true)
        try fm.createDirectory(at: dirB, withIntermediateDirectories: true)

        let payloadA = Data("Photo-A-Original".utf8)
        let payloadB = Data("Photo-B-Collision".utf8)

        let urlA = dirA.appendingPathComponent("hero.jpg")
        let urlB = dirB.appendingPathComponent("hero.jpg")
        try payloadA.write(to: urlA)
        try payloadB.write(to: urlB)

        let photoA = PhotoItem(
            url: urlA,
            fileName: "hero.jpg",
            relativePath: "SetA/hero.jpg",
            fileExtension: "jpg",
            fileSize: Int64(payloadA.count),
            rating: 5
        )
        let photoB = PhotoItem(
            url: urlB,
            fileName: "hero.jpg",
            relativePath: "SetB/hero.jpg",
            fileExtension: "jpg",
            fileSize: Int64(payloadB.count),
            rating: 5
        )

        let options = ExportOptions(
            destinationURL: exportDest,
            fileMode: .both,
            operation: .copy,
            organizeByRating: true
        )

        let result = await ExportService.export(photos: [photoA, photoB], options: options)

        XCTAssertEqual(result.exportedFileCount, 2)
        XCTAssertEqual(result.skippedPhotoCount, 0)
        XCTAssertTrue(result.failures.isEmpty)
        XCTAssertEqual(result.totalBytes, Int64(payloadA.count + payloadB.count))

        let fiveStarDir = exportDest.appendingPathComponent("5_Stars", isDirectory: true)
        let exportedFirst = fiveStarDir.appendingPathComponent("hero.jpg")
        let exportedSecond = fiveStarDir.appendingPathComponent("hero_1.jpg")

        XCTAssertTrue(fm.fileExists(atPath: exportedFirst.path))
        XCTAssertTrue(fm.fileExists(atPath: exportedSecond.path))
        XCTAssertEqual(try Data(contentsOf: exportedFirst), payloadA)
        XCTAssertEqual(try Data(contentsOf: exportedSecond), payloadB)

        // Originals must still exist in .copy mode.
        XCTAssertTrue(fm.fileExists(atPath: urlA.path))
        XCTAssertTrue(fm.fileExists(atPath: urlB.path))
    }

    func testExportServiceShareURLsSmartDefaultsToJPEGForPairsAndRespectsExplicitMode() {
        let pairedJPG = sampleFolder.appendingPathComponent("IMG_2001.JPG")
        let pairedRAW = sampleFolder.appendingPathComponent("IMG_2001.ARW")
        let soloRAW = sampleFolder.appendingPathComponent("IMG_2002.RAF")

        let pairedItem = PhotoItem(
            url: pairedJPG,
            fileName: "IMG_2001.JPG",
            relativePath: "IMG_2001.JPG",
            fileExtension: "jpg",
            fileSize: 1_500,
            pairedRAWURL: pairedRAW,
            pairedRAWRelativePath: "IMG_2001.ARW",
            pairedRAWFileExtension: "arw",
            pairedRAWFileSize: 20_000
        )
        let soloRAWItem = PhotoItem(
            url: soloRAW,
            fileName: "IMG_2002.RAF",
            relativePath: "IMG_2002.RAF",
            fileExtension: "raf",
            fileSize: 25_000,
            isRAW: true
        )

        // Default smart share (nil fileMode): sends compatible JPEG for paired items + standalone RAW
        let smartURLs = ExportService.shareURLs(for: [pairedItem, soloRAWItem])
        XCTAssertEqual(smartURLs, [pairedJPG, soloRAW])

        // Explicit .both includes both paired JPEG and paired RAW
        let bothURLs = ExportService.shareURLs(for: [pairedItem, soloRAWItem], fileMode: .both)
        XCTAssertEqual(bothURLs, [pairedJPG, pairedRAW, soloRAW])

        // Explicit .rawOnly sends only RAWs
        let rawOnlyURLs = ExportService.shareURLs(for: [pairedItem, soloRAWItem], fileMode: .rawOnly)
        XCTAssertEqual(rawOnlyURLs, [pairedRAW, soloRAW])
    }

    // MARK: - TrashService.totalSize Tests

    func testTrashServiceTotalSizeIncludesPairedRAWSize() {
        let paired = PhotoItem(
            url: sampleFolder.appendingPathComponent("IMG_1001.JPG"),
            fileName: "IMG_1001.JPG",
            relativePath: "IMG_1001.JPG",
            fileExtension: "jpg",
            fileSize: 2_000,
            pairedRAWURL: sampleFolder.appendingPathComponent("IMG_1001.ARW"),
            pairedRAWRelativePath: "IMG_1001.ARW",
            pairedRAWFileExtension: "arw",
            pairedRAWFileSize: 18_000
        )

        let single = PhotoItem(
            url: sampleFolder.appendingPathComponent("IMG_1002.JPG"),
            fileName: "IMG_1002.JPG",
            relativePath: "IMG_1002.JPG",
            fileExtension: "jpg",
            fileSize: 3_500
        )

        XCTAssertEqual(TrashService.totalSize(of: [paired]), 20_000)
        XCTAssertEqual(TrashService.totalSize(of: [paired, single]), 23_500)
    }

    // MARK: - AppSettings Round-Trip & Backwards Compatibility Tests

    func testAppSettingsRoundTripWithAppearanceAndPairing() throws {
        let original = AppSettings(
            language: .english,
            thumbnailCacheLimitMB: 100,
            previewCacheLimitMB: 200,
            scanSubfolders: true,
            autoAdvanceAfterRate: true,
            autoAdvanceAfterReject: false,
            showMemoryInStatusBar: false,
            thumbnailSize: 210,
            recentFolders: ["/Users/test/Photos"],
            appearance: .light,
            pairRAWWithJPEG: false
        )

        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)

        XCTAssertEqual(decoded, original)
        XCTAssertEqual(decoded.appearance, .light)
        XCTAssertFalse(decoded.pairRAWWithJPEG)
    }

    func testAppSettingsBackwardsCompatibleDecodingWhenNewKeysOmitted() throws {
        // Legacy v0.1.0 JSON payload without `appearance` and `pairRAWWithJPEG`.
        let legacyJSON = """
        {
          "language": "simplifiedChinese",
          "thumbnailCacheLimitMB": 90,
          "previewCacheLimitMB": 160,
          "scanSubfolders": true,
          "autoAdvanceAfterRate": false,
          "autoAdvanceAfterReject": true,
          "showMemoryInStatusBar": true,
          "thumbnailSize": 195,
          "recentFolders": ["/tmp/shoot"]
        }
        """

        let decoded = try JSONDecoder().decode(AppSettings.self, from: Data(legacyJSON.utf8))

        XCTAssertEqual(decoded.language, .simplifiedChinese)
        XCTAssertEqual(decoded.thumbnailCacheLimitMB, 90)
        XCTAssertEqual(decoded.previewCacheLimitMB, 160)
        XCTAssertTrue(decoded.scanSubfolders)
        XCTAssertEqual(decoded.thumbnailSize, 195)
        XCTAssertEqual(decoded.recentFolders, ["/tmp/shoot"])

        // Default values for v0.2.0 fields when omitted.
        XCTAssertEqual(decoded.appearance, .system)
        XCTAssertTrue(decoded.pairRAWWithJPEG)
    }
}
