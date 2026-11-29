import Foundation
import ImageIO

/// Reads EXIF and image technical metadata directly via `ImageIO` without decoding pixel buffers.
public enum ExifReader {
    public static func read(from url: URL) async -> PhotoExif {
        await Task.detached(priority: .utility) {
            readSync(from: url)
        }.value
    }

    private static func readSync(from url: URL) -> PhotoExif {
        let options: [CFString: Any] = [
            kCGImageSourceShouldCache: false
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, options as CFDictionary),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            return PhotoExif()
        }

        let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let exifAux = properties[kCGImagePropertyExifAuxDictionary] as? [CFString: Any]

        let cameraMake = cleanString(tiff?[kCGImagePropertyTIFFMake])
        let cameraModel = cleanString(tiff?[kCGImagePropertyTIFFModel])
        let lensModel = cleanString(exif?[kCGImagePropertyExifLensModel])
            ?? cleanString(exifAux?[kCGImagePropertyExifAuxLensModel])

        let focalLength = formatFocalLength(exif?[kCGImagePropertyExifFocalLength])
        let aperture = formatAperture(exif?[kCGImagePropertyExifFNumber])
        let shutterSpeed = formatShutterSpeed(exif?[kCGImagePropertyExifExposureTime])
        let iso = formatISO(exif?[kCGImagePropertyExifISOSpeedRatings])

        let dateString = cleanString(exif?[kCGImagePropertyExifDateTimeOriginal])
            ?? cleanString(exif?[kCGImagePropertyExifDateTimeDigitized])
            ?? cleanString(tiff?[kCGImagePropertyTIFFDateTime])
        let dateTaken = dateString.flatMap(parseExifDate)

        let pixelWidth = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue
        let pixelHeight = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue
        let colorProfile = cleanString(properties[kCGImagePropertyProfileName])

        return PhotoExif(
            cameraMake: cameraMake,
            cameraModel: cameraModel,
            lensModel: lensModel,
            focalLength: focalLength,
            aperture: aperture,
            shutterSpeed: shutterSpeed,
            iso: iso,
            dateTaken: dateTaken,
            pixelWidth: pixelWidth,
            pixelHeight: pixelHeight,
            colorProfile: colorProfile
        )
    }

    // MARK: - Formatting Helpers

    private static func cleanString(_ value: Any?) -> String? {
        guard let raw = value as? String else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func formatFocalLength(_ value: Any?) -> String? {
        guard let number = (value as? NSNumber)?.doubleValue, number > 0 else { return nil }
        let rounded = number.rounded()
        if abs(number - rounded) < 0.05 {
            return "\(Int(rounded))mm"
        }
        return String(format: "%.1fmm", number)
    }

    private static func formatAperture(_ value: Any?) -> String? {
        guard let number = (value as? NSNumber)?.doubleValue, number > 0 else { return nil }
        let rounded = number.rounded()
        if abs(number - rounded) < 0.05 {
            return "f/\(Int(rounded))"
        }
        return String(format: "f/%.1f", number)
    }

    private static func formatShutterSpeed(_ value: Any?) -> String? {
        guard let seconds = (value as? NSNumber)?.doubleValue, seconds > 0 else { return nil }
        if seconds >= 1.0 {
            return String(format: "%.1fs", seconds)
        }
        let reciprocal = (1.0 / seconds).rounded()
        if reciprocal >= 1.0 {
            return "1/\(Int(reciprocal))s"
        }
        return String(format: "%.2fs", seconds)
    }

    private static func formatISO(_ value: Any?) -> String? {
        if let array = value as? [NSNumber], let first = array.first?.intValue, first > 0 {
            return "ISO \(first)"
        }
        if let single = (value as? NSNumber)?.intValue, single > 0 {
            return "ISO \(single)"
        }
        return nil
    }

    private static func parseExifDate(_ string: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter.date(from: string)
    }
}
