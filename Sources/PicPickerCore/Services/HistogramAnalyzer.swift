import AppKit
import CoreGraphics
import Foundation
import ImageIO

/// Normalized 256-bin RGB + Rec.709 luminance histogram and highlight/shadow clipping statistics.
public struct HistogramData: Equatable, Sendable {
    public let red: [Float]
    public let green: [Float]
    public let blue: [Float]
    public let luminance: [Float]
    public let highlightClippedPercent: Double
    public let shadowClippedPercent: Double

    public var hasHighlightClipping: Bool { highlightClippedPercent >= 0.5 }
    public var hasShadowClipping: Bool { shadowClippedPercent >= 0.5 }

    public init(
        red: [Float],
        green: [Float],
        blue: [Float],
        luminance: [Float],
        highlightClippedPercent: Double,
        shadowClippedPercent: Double
    ) {
        self.red = red
        self.green = green
        self.blue = blue
        self.luminance = luminance
        self.highlightClippedPercent = highlightClippedPercent
        self.shadowClippedPercent = shadowClippedPercent
    }
}

/// Low-memory ImageIO-backed RGB/luminance histogram calculator and highlight/shadow clipping overlay generator.
public enum HistogramAnalyzer {
    private static let analysisMaxPixelSize = 256
    private static let highlightThreshold: UInt8 = 253
    private static let shadowThreshold: UInt8 = 3

    /// Computes normalized 256-bin R/G/B and Rec.709 luminance histograms plus highlight/shadow clipping percentages.
    public static func compute(from cgImage: CGImage) -> HistogramData {
        let srcWidth = cgImage.width
        let srcHeight = cgImage.height
        guard srcWidth > 0, srcHeight > 0 else {
            return emptyHistogram()
        }

        let longestEdge = max(srcWidth, srcHeight)
        let targetWidth: Int
        let targetHeight: Int
        if longestEdge > analysisMaxPixelSize {
            let scale = Double(analysisMaxPixelSize) / Double(longestEdge)
            targetWidth = max(1, Int((Double(srcWidth) * scale).rounded()))
            targetHeight = max(1, Int((Double(srcHeight) * scale).rounded()))
        } else {
            targetWidth = srcWidth
            targetHeight = srcHeight
        }

        guard let pixels = renderRGBABytes(from: cgImage, width: targetWidth, height: targetHeight) else {
            return emptyHistogram()
        }

        var redBins = [Int](repeating: 0, count: 256)
        var greenBins = [Int](repeating: 0, count: 256)
        var blueBins = [Int](repeating: 0, count: 256)
        var lumBins = [Int](repeating: 0, count: 256)

        var highlightClipped = 0
        var shadowClipped = 0
        let totalPixels = targetWidth * targetHeight

        for idx in 0..<totalPixels {
            let offset = idx * 4
            let r = pixels[offset]
            let g = pixels[offset + 1]
            let b = pixels[offset + 2]

            redBins[Int(r)] += 1
            greenBins[Int(g)] += 1
            blueBins[Int(b)] += 1

            let lumDouble = 0.2126 * Double(r) + 0.7152 * Double(g) + 0.0722 * Double(b)
            let lum = min(255, max(0, Int(lumDouble.rounded())))
            lumBins[lum] += 1

            if r >= highlightThreshold || g >= highlightThreshold || b >= highlightThreshold {
                highlightClipped += 1
            }
            if r <= shadowThreshold && g <= shadowThreshold && b <= shadowThreshold {
                shadowClipped += 1
            }
        }

        // Normalize against interior bins (1...254) so extreme 0/255 clipping spikes don't crush midtones.
        // Fall back to full range (0...255) for pure black/white images where all interior bins are zero.
        let interiorMax = max(
            redBins[1..<255].max() ?? 0,
            greenBins[1..<255].max() ?? 0,
            blueBins[1..<255].max() ?? 0,
            lumBins[1..<255].max() ?? 0
        )
        let overallMax = max(
            redBins.max() ?? 0,
            greenBins.max() ?? 0,
            blueBins.max() ?? 0,
            lumBins.max() ?? 0
        )
        let normalizer = Float(max(1, interiorMax > 0 ? interiorMax : overallMax))

        let normRed = redBins.map { min(1.0, Float($0) / normalizer) }
        let normGreen = greenBins.map { min(1.0, Float($0) / normalizer) }
        let normBlue = blueBins.map { min(1.0, Float($0) / normalizer) }
        let normLum = lumBins.map { min(1.0, Float($0) / normalizer) }

        let pixelCount = Double(max(1, totalPixels))
        let highlightPercent = (Double(highlightClipped) / pixelCount) * 100.0
        let shadowPercent = (Double(shadowClipped) / pixelCount) * 100.0

        return HistogramData(
            red: normRed,
            green: normGreen,
            blue: normBlue,
            luminance: normLum,
            highlightClippedPercent: highlightPercent,
            shadowClippedPercent: shadowPercent
        )
    }

    /// Decodes a downsampled 256px thumbnail directly via ImageIO on a background task and computes its histogram.
    public static func compute(from url: URL) async -> HistogramData? {
        await Task.detached(priority: .utility) {
            guard !Task.isCancelled,
                  let cgImage = decodeDownsampledCGImage(from: url, maxPixelSize: analysisMaxPixelSize) else {
                return nil
            }
            guard !Task.isCancelled else { return nil }
            return compute(from: cgImage)
        }.value
    }

    /// Generates a transparent clipping warning overlay image:
    /// vivid red `(255, 59, 48, 210)` for blown highlights and vivid blue `(10, 132, 255, 210)` for crushed shadows.
    @MainActor
    public static func clippingOverlay(for url: URL, maxPixelSize: Int = 1200) async -> NSImage? {
        let clampedMax = max(64, maxPixelSize)
        let overlayCG: CGImage? = await Task.detached(priority: .userInitiated) {
            guard !Task.isCancelled,
                  let sourceCG = decodeDownsampledCGImage(from: url, maxPixelSize: clampedMax) else {
                return nil
            }
            guard !Task.isCancelled else { return nil }
            return makeClippingOverlayCGImage(from: sourceCG)
        }.value

        guard let overlayCG else { return nil }
        return NSImage(
            cgImage: overlayCG,
            size: NSSize(width: overlayCG.width, height: overlayCG.height)
        )
    }

    // MARK: - Private Helpers

    private static func emptyHistogram() -> HistogramData {
        let zeros = [Float](repeating: 0, count: 256)
        return HistogramData(
            red: zeros,
            green: zeros,
            blue: zeros,
            luminance: zeros,
            highlightClippedPercent: 0,
            shadowClippedPercent: 0
        )
    }

    private static func decodeDownsampledCGImage(from url: URL, maxPixelSize: Int) -> CGImage? {
        let sourceOptions: [CFString: Any] = [
            kCGImageSourceShouldCache: false,
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions as CFDictionary) else {
            return nil
        }

        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCache: false,
            kCGImageSourceShouldCacheImmediately: false,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary)
    }

    private static func renderRGBABytes(from cgImage: CGImage, width: Int, height: Int) -> [UInt8]? {
        let bytesPerRow = width * 4
        var buffer = [UInt8](repeating: 0, count: bytesPerRow * height)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

        let rendered: Bool = buffer.withUnsafeMutableBytes { rawBuffer in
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
                return false
            }
            context.interpolationQuality = .low
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return rendered ? buffer : nil
    }

    private static func makeClippingOverlayCGImage(from cgImage: CGImage) -> CGImage? {
        let width = cgImage.width
        let height = cgImage.height
        guard width > 0, height > 0,
              let srcPixels = renderRGBABytes(from: cgImage, width: width, height: height) else {
            return nil
        }

        let totalPixels = width * height
        var overlayPixels = [UInt8](repeating: 0, count: totalPixels * 4)

        for idx in 0..<totalPixels {
            let offset = idx * 4
            let r = srcPixels[offset]
            let g = srcPixels[offset + 1]
            let b = srcPixels[offset + 2]

            if r >= highlightThreshold || g >= highlightThreshold || b >= highlightThreshold {
                overlayPixels[offset] = 255
                overlayPixels[offset + 1] = 59
                overlayPixels[offset + 2] = 48
                overlayPixels[offset + 3] = 210
            } else if r <= shadowThreshold && g <= shadowThreshold && b <= shadowThreshold {
                overlayPixels[offset] = 10
                overlayPixels[offset + 1] = 132
                overlayPixels[offset + 2] = 255
                overlayPixels[offset + 3] = 210
            }
        }

        let data = Data(overlayPixels)
        guard let provider = CGDataProvider(data: data as CFData) else {
            return nil
        }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo(
            rawValue: CGImageAlphaInfo.last.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        )

        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo,
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )
    }
}
