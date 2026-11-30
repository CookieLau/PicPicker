import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import PicPickerCore

final class ImagePipelineAndExifTests: XCTestCase {
    private var tempDir: URL!
    private var pngURL: URL!
    private var jpegURL: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PicPicker-ImagePipelineTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        pngURL = tempDir.appendingPathComponent("sample_1200x800.png")
        jpegURL = tempDir.appendingPathComponent("sample_1200x800.jpg")

        try createTestImage(at: pngURL, width: 1200, height: 800, type: UTType.png.identifier as CFString)
        try createTestImage(at: jpegURL, width: 1200, height: 800, type: UTType.jpeg.identifier as CFString)
    }

    override func tearDownWithError() throws {
        if let dir = tempDir {
            try? FileManager.default.removeItem(at: dir)
        }
        tempDir = nil
        pngURL = nil
        jpegURL = nil
        try super.tearDownWithError()
    }

    // MARK: - Test Image Generator

    private func createTestImage(at url: URL, width: Int, height: Int, type: CFString) throws {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            throw NSError(domain: "ImagePipelineAndExifTests", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Failed to create CGContext"
            ])
        }

        context.setFillColor(CGColor(red: 0.15, green: 0.45, blue: 0.75, alpha: 1.0))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(CGColor(red: 0.95, green: 0.65, blue: 0.15, alpha: 1.0))
        context.fill(CGRect(x: 100, y: 100, width: 400, height: 300))

        guard let cgImage = context.makeImage(),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, type, 1, nil) else {
            throw NSError(domain: "ImagePipelineAndExifTests", code: 2, userInfo: [
                NSLocalizedDescriptionKey: "Failed to create CGImageDestination"
            ])
        }

        CGImageDestinationAddImage(destination, cgImage, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw NSError(domain: "ImagePipelineAndExifTests", code: 3, userInfo: [
                NSLocalizedDescriptionKey: "Failed to finalize image file"
            ])
        }
    }

    // MARK: - ImagePipeline Tests

    @MainActor
    func testThumbnailDownsamplesBelowMaxPixelSize() async throws {
        let pipeline = ImagePipeline(thumbnailCacheLimitMB: 8, previewCacheLimitMB: 16)

        let thumbOpt = await pipeline.thumbnail(for: pngURL, maxPixelSize: 200)
        let thumb = try XCTUnwrap(thumbOpt)
        let maxPointDim = max(thumb.size.width, thumb.size.height)
        XCTAssertGreaterThan(maxPointDim, 0)
        XCTAssertLessThanOrEqual(maxPointDim, 200)

        if let cgImage = thumb.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            XCTAssertLessThanOrEqual(max(cgImage.width, cgImage.height), 200)
            XCTAssertLessThan(cgImage.width, 1200)
            XCTAssertLessThan(cgImage.height, 800)
        }
    }

    @MainActor
    func testPreviewDownsamplesBelowMaxPixelSize() async throws {
        let pipeline = ImagePipeline(thumbnailCacheLimitMB: 8, previewCacheLimitMB: 16)

        let previewOpt = await pipeline.preview(for: jpegURL, maxPixelSize: 600)
        let preview = try XCTUnwrap(previewOpt)
        let maxPointDim = max(preview.size.width, preview.size.height)
        XCTAssertGreaterThan(maxPointDim, 0)
        XCTAssertLessThanOrEqual(maxPointDim, 600)

        if let cgImage = preview.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            XCTAssertLessThanOrEqual(max(cgImage.width, cgImage.height), 600)
        }
    }

    @MainActor
    func testClearAllCachesResetsSafely() async {
        let pipeline = ImagePipeline(thumbnailCacheLimitMB: 8, previewCacheLimitMB: 16)

        let firstThumb = await pipeline.thumbnail(for: pngURL, maxPixelSize: 200)
        XCTAssertNotNil(firstThumb)

        pipeline.clearAllCaches()

        let reloadedThumb = await pipeline.thumbnail(for: pngURL, maxPixelSize: 200)
        XCTAssertNotNil(reloadedThumb)
        XCTAssertLessThanOrEqual(max(reloadedThumb?.size.width ?? 0, reloadedThumb?.size.height ?? 0), 200)
    }

    // MARK: - ExifReader Tests

    func testExifReaderExtractsPixelDimensionsAndResolutionText() async {
        let pngExif = await ExifReader.read(from: pngURL)
        XCTAssertEqual(pngExif.pixelWidth, 1200)
        XCTAssertEqual(pngExif.pixelHeight, 800)
        XCTAssertEqual(pngExif.resolutionText, "1200 × 800")

        let jpegExif = await ExifReader.read(from: jpegURL)
        XCTAssertEqual(jpegExif.pixelWidth, 1200)
        XCTAssertEqual(jpegExif.pixelHeight, 800)
        XCTAssertEqual(jpegExif.resolutionText, "1200 × 800")
    }

    // MARK: - MemoryMonitor Tests

    func testMemoryMonitorReturnsPositiveFootprintAndFormattedString() {
        let snapshot = MemoryMonitor.currentFootprint()
        XCTAssertGreaterThan(snapshot.residentBytes, 0)
        XCTAssertFalse(snapshot.formatted.isEmpty)
        XCTAssertTrue(snapshot.formatted.hasSuffix("MB") || snapshot.formatted.hasSuffix("GB"))
    }

    // MARK: - LocalizationManager Tests

    func testLocalizationManagerReturnsLocalizedStrings() {
        let enAppName = LocalizationManager.string("app.name", language: .english)
        let zhAppName = LocalizationManager.string("app.name", language: .simplifiedChinese)
        XCTAssertFalse(enAppName.isEmpty)
        XCTAssertFalse(zhAppName.isEmpty)

        let enOpenFolder = LocalizationManager.string("welcome.open_folder", language: .english)
        let zhOpenFolder = LocalizationManager.string("welcome.open_folder", language: .simplifiedChinese)
        XCTAssertFalse(enOpenFolder.isEmpty)
        XCTAssertFalse(zhOpenFolder.isEmpty)
        XCTAssertNotEqual(enOpenFolder, zhOpenFolder)
    }
}
