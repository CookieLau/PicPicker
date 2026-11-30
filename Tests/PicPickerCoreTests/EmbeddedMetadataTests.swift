import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import PicPickerCore

final class EmbeddedMetadataTests: XCTestCase {
    private var tempRoot: URL!
    private var sampleFolder: URL!
    private var exportDest: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        let fm = FileManager.default
        tempRoot = fm.temporaryDirectory
            .appendingPathComponent("PicPicker-EmbeddedMetadataTests-\(UUID().uuidString)", isDirectory: true)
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

    // MARK: - Helpers

    /// Generates a real 8-bit RGB JPEG image at `url` with the given pixel dimensions.
    private func createSampleJPEG(at url: URL, width: Int = 320, height: Int = 240) throws {
        let bytesPerPixel = 4
        let bytesPerRow = width * bytesPerPixel
        var pixels = [UInt8](repeating: 0, count: height * bytesPerRow)

        for y in 0..<height {
            for x in 0..<width {
                let offset = y * bytesPerRow + x * bytesPerPixel
                pixels[offset] = UInt8((x * 255) / max(width - 1, 1))
                pixels[offset + 1] = UInt8((y * 255) / max(height - 1, 1))
                pixels[offset + 2] = 128
                pixels[offset + 3] = 255
            }
        }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue

        let cgImage: CGImage? = pixels.withUnsafeMutableBytes { rawBuffer in
            guard let baseAddress = rawBuffer.baseAddress,
                  let context = CGContext(
                      data: baseAddress,
                      width: width,
                      height: height,
                      bitsPerComponent: 8,
                      bytesPerRow: bytesPerRow,
                      space: colorSpace,
                      bitmapInfo: bitmapInfo
                  ) else {
                return nil
            }
            return context.makeImage()
        }

        guard let image = cgImage else {
            throw NSError(
                domain: "EmbeddedMetadataTests",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Failed to construct CGImage"]
            )
        }

        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            throw NSError(
                domain: "EmbeddedMetadataTests",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "Failed to create JPEG CGImageDestination"]
            )
        }

        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw NSError(
                domain: "EmbeddedMetadataTests",
                code: 3,
                userInfo: [NSLocalizedDescriptionKey: "Failed to finalize JPEG file"]
            )
        }
    }

    /// Reads pixel width and height of an image file using ImageIO without decoding pixel buffers.
    private func readPixelDimensions(at url: URL) -> (width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int else {
            return nil
        }
        return (width: width, height: height)
    }

    // MARK: - Tests

    func testLosslessEmbedAndReadRoundTripOnJPEG() throws {
        let jpegURL = sampleFolder.appendingPathComponent("roundtrip_320x240.jpg")
        try createSampleJPEG(at: jpegURL, width: 320, height: 240)

        XCTAssertTrue(EmbeddedMetadataService.canEmbedMetadata(url: jpegURL))

        try EmbeddedMetadataService.writeEmbeddedMetadata(
            to: jpegURL,
            rating: 5,
            isRejected: false,
            tagNames: ["Landscape", "人物A"],
            preserveModificationDate: true
        )

        let metadata = try XCTUnwrap(EmbeddedMetadataService.readEmbeddedMetadata(from: jpegURL))
        XCTAssertEqual(metadata.rating, 5)
        XCTAssertFalse(metadata.isRejected)
        XCTAssertEqual(metadata.keywords.count, 2)
        XCTAssertEqual(Set(metadata.keywords), Set(["Landscape", "人物A"]))

        let dimensions = try XCTUnwrap(readPixelDimensions(at: jpegURL))
        XCTAssertEqual(dimensions.width, 320)
        XCTAssertEqual(dimensions.height, 240)
    }

    func testLosslessEmbedRejectedPhotoSetsNegativeOne() throws {
        let jpegURL = sampleFolder.appendingPathComponent("rejected_photo.jpg")
        try createSampleJPEG(at: jpegURL, width: 320, height: 240)

        try EmbeddedMetadataService.writeEmbeddedMetadata(
            to: jpegURL,
            rating: 0,
            isRejected: true,
            tagNames: [],
            preserveModificationDate: true
        )

        let metadata = try XCTUnwrap(EmbeddedMetadataService.readEmbeddedMetadata(from: jpegURL))
        XCTAssertTrue(metadata.isRejected)
        XCTAssertEqual(metadata.rating, 0)
        XCTAssertTrue(metadata.keywords.isEmpty)
    }

    func testExportWithEmbedMetadataWritesToCopyWithoutMutatingOriginal() async throws {
        let originalURL = sampleFolder.appendingPathComponent("IMG_1001.JPG")
        try createSampleJPEG(at: originalURL, width: 320, height: 240)

        XCTAssertNil(EmbeddedMetadataService.readEmbeddedMetadata(from: originalURL))

        let fileSize = try Int64(Data(contentsOf: originalURL).count)
        let landscapeTag = PhotoTag(
            name: "Landscape",
            category: .scene,
            colorHex: "#34C759",
            shortcutKey: "l"
        )
        let photo = PhotoItem(
            url: originalURL,
            fileName: "IMG_1001.JPG",
            relativePath: "IMG_1001.JPG",
            fileExtension: "jpg",
            fileSize: fileSize,
            isRAW: false,
            rating: 4,
            isRejected: false,
            tagIDs: [landscapeTag.id]
        )

        let options = ExportOptions(
            destinationURL: exportDest,
            fileMode: .both,
            operation: .copy,
            organizeByRating: false,
            embedMetadata: true
        )

        let result = await ExportService.export(
            photos: [photo],
            options: options,
            tags: [landscapeTag]
        )

        XCTAssertEqual(result.exportedFileCount, 1)
        XCTAssertTrue(result.failures.isEmpty)

        let exportedURL = exportDest.appendingPathComponent("IMG_1001.JPG")
        XCTAssertTrue(FileManager.default.fileExists(atPath: exportedURL.path))

        let exportedMetadata = try XCTUnwrap(EmbeddedMetadataService.readEmbeddedMetadata(from: exportedURL))
        XCTAssertEqual(exportedMetadata.rating, 4)
        XCTAssertFalse(exportedMetadata.isRejected)
        XCTAssertEqual(Set(exportedMetadata.keywords), Set(["Landscape"]))

        // The original source file must remain untouched with no embedded rating/keywords.
        XCTAssertNil(EmbeddedMetadataService.readEmbeddedMetadata(from: originalURL))
    }

    func testWriteMetadataToFilesEmbedsJPEGAndWritesXmpForRAW() async throws {
        let jpgURL = sampleFolder.appendingPathComponent("IMG_2001.JPG")
        let pairedRAWURL = sampleFolder.appendingPathComponent("IMG_2001.ARW")
        let standaloneRAWURL = sampleFolder.appendingPathComponent("IMG_2002.NEF")

        try createSampleJPEG(at: jpgURL, width: 320, height: 240)
        let pairedRAWBytes = Data(repeating: 0xAB, count: 512)
        let standaloneRAWBytes = Data(repeating: 0xCD, count: 768)
        try pairedRAWBytes.write(to: pairedRAWURL)
        try standaloneRAWBytes.write(to: standaloneRAWURL)

        XCTAssertTrue(EmbeddedMetadataService.canEmbedMetadata(url: jpgURL))
        XCTAssertFalse(EmbeddedMetadataService.canEmbedMetadata(url: pairedRAWURL))
        XCTAssertFalse(EmbeddedMetadataService.canEmbedMetadata(url: standaloneRAWURL))

        let landscapeTag = PhotoTag(name: "Landscape", category: .scene, colorHex: "#34C759", shortcutKey: "l")
        let portraitTag = PhotoTag(name: "Portrait", category: .scene, colorHex: "#FF9F0A", shortcutKey: "p")
        let tags = [landscapeTag, portraitTag]

        let jpgSize = try Int64(Data(contentsOf: jpgURL).count)
        let pairedPhoto = PhotoItem(
            url: jpgURL,
            fileName: "IMG_2001.JPG",
            relativePath: "IMG_2001.JPG",
            fileExtension: "jpg",
            fileSize: jpgSize,
            isRAW: false,
            rating: 5,
            isRejected: false,
            tagIDs: [landscapeTag.id],
            pairedRAWURL: pairedRAWURL,
            pairedRAWRelativePath: "IMG_2001.ARW",
            pairedRAWFileExtension: "arw",
            pairedRAWFileSize: Int64(pairedRAWBytes.count)
        )

        let standaloneRAWPhoto = PhotoItem(
            url: standaloneRAWURL,
            fileName: "IMG_2002.NEF",
            relativePath: "IMG_2002.NEF",
            fileExtension: "nef",
            fileSize: Int64(standaloneRAWBytes.count),
            isRAW: true,
            rating: 3,
            isRejected: false,
            tagIDs: [portraitTag.id]
        )

        let result = await EmbeddedMetadataService.writeMetadataToFiles(
            for: [pairedPhoto, standaloneRAWPhoto],
            tags: tags
        )

        XCTAssertEqual(result.embeddedCount, 1)
        XCTAssertGreaterThanOrEqual(result.sidecarCount, 1)
        XCTAssertTrue(result.failures.isEmpty)

        // JPEG must have embedded metadata written directly into it.
        let embeddedJPG = try XCTUnwrap(EmbeddedMetadataService.readEmbeddedMetadata(from: jpgURL))
        XCTAssertEqual(embeddedJPG.rating, 5)
        XCTAssertFalse(embeddedJPG.isRejected)
        XCTAssertEqual(Set(embeddedJPG.keywords), Set(["Landscape"]))

        // Standalone RAW must have a matching .xmp sidecar with its rating and tag.
        let standaloneSidecarURL = sampleFolder.appendingPathComponent("IMG_2002.xmp")
        XCTAssertTrue(FileManager.default.fileExists(atPath: standaloneSidecarURL.path))
        let parsedStandalone = try XCTUnwrap(XmpService.parseSidecar(at: standaloneSidecarURL))
        XCTAssertEqual(parsedStandalone.rating, 3)
        XCTAssertFalse(parsedStandalone.isRejected)
        XCTAssertEqual(Set(parsedStandalone.keywords), Set(["Portrait"]))

        // Neither RAW file's raw bytes may be mutated.
        XCTAssertEqual(try Data(contentsOf: pairedRAWURL), pairedRAWBytes)
        XCTAssertEqual(try Data(contentsOf: standaloneRAWURL), standaloneRAWBytes)
    }
}
