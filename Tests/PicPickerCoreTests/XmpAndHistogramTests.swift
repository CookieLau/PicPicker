import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import PicPickerCore

final class XmpAndHistogramTests: XCTestCase {
    private var tempDir: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PicPicker-XmpAndHistogramTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let dir = tempDir {
            try? FileManager.default.removeItem(at: dir)
        }
        tempDir = nil
        try super.tearDownWithError()
    }

    // MARK: - Helpers

    /// Creates an RGBA 8-bit `CGImage` filled with exact RGB byte values.
    private func makeSolidCGImage(
        width: Int,
        height: Int,
        red: UInt8,
        green: UInt8,
        blue: UInt8
    ) throws -> CGImage {
        let bytesPerPixel = 4
        let bytesPerRow = width * bytesPerPixel
        var pixels = [UInt8](repeating: 0, count: height * bytesPerRow)

        for offset in stride(from: 0, to: pixels.count, by: bytesPerPixel) {
            pixels[offset] = red
            pixels[offset + 1] = green
            pixels[offset + 2] = blue
            pixels[offset + 3] = 255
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
                domain: "XmpAndHistogramTests",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Failed to create solid CGImage"]
            )
        }
        return image
    }

    /// Writes a `CGImage` to disk as a PNG file.
    private func writePNG(_ image: CGImage, to url: URL) throws {
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            throw NSError(
                domain: "XmpAndHistogramTests",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "Failed to create PNG CGImageDestination"]
            )
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw NSError(
                domain: "XmpAndHistogramTests",
                code: 3,
                userInfo: [NSLocalizedDescriptionKey: "Failed to finalize PNG image"]
            )
        }
    }

    // MARK: - XMP Sidecar Tests

    func testXmpGenerationAndParseRoundTripForRatedTaggedPhoto() throws {
        let tagNames = ["Landscape", "人物A", "Food & Drink"]
        let xml = XmpService.generateXmpXML(rating: 5, isRejected: false, tagNames: tagNames)

        XCTAssertTrue(xml.contains("xmp:Rating=\"5\""))
        XCTAssertTrue(xml.contains("Food &amp; Drink"))

        let sidecarURL = tempDir.appendingPathComponent("IMG_0100.xmp")
        try xml.write(to: sidecarURL, atomically: true, encoding: .utf8)

        let parsed = try XCTUnwrap(XmpService.parseSidecar(at: sidecarURL))
        XCTAssertEqual(parsed.rating, 5)
        XCTAssertFalse(parsed.isRejected)
        XCTAssertEqual(parsed.keywords.count, 3)
        XCTAssertEqual(Set(parsed.keywords), Set(tagNames))
    }

    func testXmpRejectedPhotoEncodesNegativeOneRating() throws {
        let xml = XmpService.generateXmpXML(rating: 3, isRejected: true, tagNames: [])

        XCTAssertTrue(xml.contains("xmp:Rating=\"-1\""))
        XCTAssertTrue(xml.contains("xmp:Label=\"Red\""))

        let sidecarURL = tempDir.appendingPathComponent("IMG_0200.xmp")
        try xml.write(to: sidecarURL, atomically: true, encoding: .utf8)

        let parsed = try XCTUnwrap(XmpService.parseSidecar(at: sidecarURL))
        XCTAssertTrue(parsed.isRejected)
        XCTAssertEqual(parsed.rating, 0)
    }

    func testXmpExportSidecarsWritesNextToPhotosAndDeduplicates() async throws {
        let jpgURL = tempDir.appendingPathComponent("IMG_0001.JPG")
        let pairedRAWURL = tempDir.appendingPathComponent("IMG_0001.ARW")
        let standaloneRAWURL = tempDir.appendingPathComponent("IMG_0002.ARW")

        try Data(repeating: 0xAA, count: 256).write(to: jpgURL)
        try Data(repeating: 0xBB, count: 512).write(to: pairedRAWURL)
        try Data(repeating: 0xCC, count: 512).write(to: standaloneRAWURL)

        let landscapeTag = PhotoTag(name: "Landscape", category: .scene, colorHex: "#34C759", shortcutKey: "l")
        let portraitTag = PhotoTag(name: "Portrait", category: .scene, colorHex: "#FF9F0A", shortcutKey: "p")
        let tags = [landscapeTag, portraitTag]

        let pairedPhoto = PhotoItem(
            url: jpgURL,
            fileName: "IMG_0001.JPG",
            relativePath: "IMG_0001.JPG",
            fileExtension: "jpg",
            fileSize: 256,
            isRAW: false,
            rating: 4,
            isRejected: false,
            tagIDs: [landscapeTag.id],
            pairedRAWURL: pairedRAWURL,
            pairedRAWRelativePath: "IMG_0001.ARW",
            pairedRAWFileExtension: "arw",
            pairedRAWFileSize: 512
        )

        let standalonePhoto = PhotoItem(
            url: standaloneRAWURL,
            fileName: "IMG_0002.ARW",
            relativePath: "IMG_0002.ARW",
            fileExtension: "arw",
            fileSize: 512,
            isRAW: true,
            rating: 5,
            isRejected: false,
            tagIDs: [portraitTag.id]
        )

        let result = await XmpService.exportSidecars(
            for: [pairedPhoto, standalonePhoto],
            tags: tags,
            in: nil
        )

        XCTAssertEqual(result.writtenCount, 2)
        XCTAssertTrue(result.failures.isEmpty)

        let sidecar1URL = tempDir.appendingPathComponent("IMG_0001.xmp")
        let sidecar2URL = tempDir.appendingPathComponent("IMG_0002.xmp")

        XCTAssertTrue(FileManager.default.fileExists(atPath: sidecar1URL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: sidecar2URL.path))

        let parsed1 = try XCTUnwrap(XmpService.parseSidecar(at: sidecar1URL))
        XCTAssertEqual(parsed1.rating, 4)
        XCTAssertFalse(parsed1.isRejected)
        XCTAssertEqual(parsed1.keywords, ["Landscape"])

        let parsed2 = try XCTUnwrap(XmpService.parseSidecar(at: sidecar2URL))
        XCTAssertEqual(parsed2.rating, 5)
        XCTAssertFalse(parsed2.isRejected)
        XCTAssertEqual(parsed2.keywords, ["Portrait"])
    }

    // MARK: - HistogramAnalyzer Tests

    func testHistogramAnalyzerDetectsPureWhiteHighlightClipping() throws {
        let whiteImage = try makeSolidCGImage(width: 100, height: 100, red: 255, green: 255, blue: 255)
        let histogram = HistogramAnalyzer.compute(from: whiteImage)

        XCTAssertEqual(histogram.red.count, 256)
        XCTAssertEqual(histogram.luminance.count, 256)
        XCTAssertTrue(histogram.hasHighlightClipping)
        XCTAssertGreaterThan(histogram.highlightClippedPercent, 95.0)
        XCTAssertFalse(histogram.hasShadowClipping)
    }

    func testHistogramAnalyzerDetectsPureBlackShadowClipping() throws {
        let blackImage = try makeSolidCGImage(width: 100, height: 100, red: 0, green: 0, blue: 0)
        let histogram = HistogramAnalyzer.compute(from: blackImage)

        XCTAssertEqual(histogram.red.count, 256)
        XCTAssertEqual(histogram.luminance.count, 256)
        XCTAssertTrue(histogram.hasShadowClipping)
        XCTAssertGreaterThan(histogram.shadowClippedPercent, 95.0)
        XCTAssertFalse(histogram.hasHighlightClipping)
    }

    @MainActor
    func testHistogramAnalyzerMidGrayHasNoClippingAndAsyncURLWorks() async throws {
        let grayImage = try makeSolidCGImage(width: 100, height: 100, red: 128, green: 128, blue: 128)
        let grayURL = tempDir.appendingPathComponent("mid_gray.png")
        try writePNG(grayImage, to: grayURL)

        let histogramOpt = await HistogramAnalyzer.compute(from: grayURL)
        let histogram = try XCTUnwrap(histogramOpt)
        XCTAssertEqual(histogram.red.count, 256)
        XCTAssertEqual(histogram.luminance.count, 256)
        XCTAssertFalse(histogram.hasHighlightClipping)
        XCTAssertFalse(histogram.hasShadowClipping)

        let overlayOpt = await HistogramAnalyzer.clippingOverlay(for: grayURL, maxPixelSize: 200)
        let overlay = try XCTUnwrap(overlayOpt)
        XCTAssertGreaterThan(overlay.size.width, 0)
        XCTAssertGreaterThan(overlay.size.height, 0)
    }

    // MARK: - Reserved Shortcut Tests

    func testKeyJIsReservedForClippingWarning() {
        XCTAssertNotNil(ReservedShortcuts.globalKeys["j"])

        let result = ShortcutValidator.validate("j", forTagID: nil, existingTags: [])
        guard case .reservedByGlobal(let descriptionKey) = result else {
            XCTFail("Expected .reservedByGlobal for 'j', got \(result)")
            return
        }
        XCTAssertEqual(descriptionKey, ReservedShortcuts.globalKeys["j"])
    }
}
