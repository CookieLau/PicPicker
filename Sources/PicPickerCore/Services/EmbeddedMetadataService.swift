import Foundation
import ImageIO

/// Rating, rejection flag, and keyword tags read from an image file's embedded metadata.
public struct EmbeddedPhotoMetadata: Equatable, Sendable {
    public let rating: Int
    public let isRejected: Bool
    public let keywords: [String]

    public init(rating: Int, isRejected: Bool, keywords: [String]) {
        self.rating = rating
        self.isRejected = isRejected
        self.keywords = keywords
    }
}

/// Summary result of writing metadata into original image files and/or RAW XMP sidecars.
public struct MetadataWriteResult: Sendable {
    public let embeddedCount: Int
    public let sidecarCount: Int
    public let failures: [(fileName: String, message: String)]

    public init(
        embeddedCount: Int,
        sidecarCount: Int,
        failures: [(fileName: String, message: String)]
    ) {
        self.embeddedCount = embeddedCount
        self.sidecarCount = sidecarCount
        self.failures = failures
    }
}

/// Errors thrown while reading or losslessly writing embedded image metadata.
public enum EmbeddedMetadataError: Error, LocalizedError, Sendable {
    case unsupportedFormat
    case readFailed
    case destinationCreateFailed
    case writeFailed

    public var errorDescription: String? {
        switch self {
        case .unsupportedFormat:
            return "File format does not support lossless embedded metadata writing."
        case .readFailed:
            return "Failed to read image source or type information."
        case .destinationCreateFailed:
            return "Failed to create temporary image destination."
        case .writeFailed:
            return "Failed to copy image source with updated metadata."
        }
    }
}

/// Reads and losslessly writes XMP / Dublin Core metadata (star ratings, rejection, keywords)
/// directly inside standard raster image files via ImageIO without re-encoding image pixels.
public enum EmbeddedMetadataService {
    /// Lowercased file extensions supported for lossless in-place metadata embedding.
    public static let embeddableExtensions: Set<String> = [
        "jpg", "jpeg", "heic", "heif", "tif", "tiff", "png",
    ]

    /// Returns `true` if `url` has an extension that supports lossless metadata embedding.
    public static func canEmbedMetadata(url: URL) -> Bool {
        embeddableExtensions.contains(url.pathExtension.lowercased())
    }

    /// Reads embedded XMP/EXIF/TIFF rating, rejection flag, and `dc:subject` keywords without decoding pixels.
    /// Returns `nil` when no rating, rejection flag, or keywords are present.
    public static func readEmbeddedMetadata(from url: URL) -> EmbeddedPhotoMetadata? {
        let sourceOptions: [CFString: Any] = [
            kCGImageSourceShouldCache: false,
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions as CFDictionary) else {
            return nil
        }

        var rating = 0
        var isRejected = false
        var keywords: [String] = []

        if let metadata = CGImageSourceCopyMetadataAtIndex(source, 0, nil) {
            if let ratingStr = CGImageMetadataCopyStringValueWithPath(metadata, nil, "xmp:Rating" as CFString) as String? {
                let trimmed = ratingStr.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed == "-1" {
                    isRejected = true
                    rating = 0
                } else if let value = Int(trimmed) {
                    if value < 0 {
                        isRejected = true
                        rating = 0
                    } else if (1...5).contains(value) {
                        rating = value
                    }
                }
            }

            if let subjectTag = CGImageMetadataCopyTagWithPath(metadata, nil, "dc:subject" as CFString),
               let rawValue = CGImageMetadataTagCopyValue(subjectTag) {
                keywords = extractKeywords(from: rawValue)
            }
        }

        if rating == 0 && !isRejected,
           let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
            if let fallbackRating = extractPropertyRating(from: properties) {
                if fallbackRating < 0 {
                    isRejected = true
                    rating = 0
                } else if (1...5).contains(fallbackRating) {
                    rating = fallbackRating
                }
            }
        }

        if rating == 0 && !isRejected && keywords.isEmpty {
            return nil
        }

        return EmbeddedPhotoMetadata(
            rating: rating,
            isRejected: isRejected,
            keywords: keywords
        )
    }

    /// Losslessly writes `xmp:Rating`, `xmp:Label`, and `dc:subject` metadata into `url`
    /// using `CGImageDestinationCopyImageSource` (zero pixel re-encoding) and atomic replacement.
    public static func writeEmbeddedMetadata(
        to url: URL,
        rating: Int,
        isRejected: Bool,
        tagNames: [String],
        preserveModificationDate: Bool = true
    ) throws {
        guard canEmbedMetadata(url: url) else {
            throw EmbeddedMetadataError.unsupportedFormat
        }

        let originalModDate: Date? = preserveModificationDate
            ? (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
            : nil

        let sourceOptions: [CFString: Any] = [
            kCGImageSourceShouldCache: false,
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions as CFDictionary),
              let uti = CGImageSourceGetType(source) else {
            throw EmbeddedMetadataError.readFailed
        }

        let mutableMeta: CGMutableImageMetadata
        if let existing = CGImageSourceCopyMetadataAtIndex(source, 0, nil),
           let copy = CGImageMetadataCreateMutableCopy(existing) {
            mutableMeta = copy
        } else {
            mutableMeta = CGImageMetadataCreateMutable()
        }

        CGImageMetadataRegisterNamespaceForPrefix(
            mutableMeta,
            "http://ns.adobe.com/xap/1.0/" as CFString,
            "xmp" as CFString,
            nil
        )
        CGImageMetadataRegisterNamespaceForPrefix(
            mutableMeta,
            "http://purl.org/dc/elements/1.1/" as CFString,
            "dc" as CFString,
            nil
        )

        let ratingValue = isRejected ? "-1" : "\(max(0, min(5, rating)))"
        CGImageMetadataSetValueWithPath(
            mutableMeta,
            nil,
            "xmp:Rating" as CFString,
            ratingValue as CFString
        )

        if isRejected {
            CGImageMetadataSetValueWithPath(
                mutableMeta,
                nil,
                "xmp:Label" as CFString,
                "Red" as CFString
            )
        } else {
            CGImageMetadataRemoveTagWithPath(
                mutableMeta,
                nil,
                "xmp:Label" as CFString
            )
        }

        let cleanNames = Array(
            Set(
                tagNames
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
            )
        ).sorted()

        if !cleanNames.isEmpty {
            if let subjectTag = CGImageMetadataTagCreate(
                kCGImageMetadataNamespaceDublinCore,
                kCGImageMetadataPrefixDublinCore,
                "subject" as CFString,
                .arrayUnordered,
                cleanNames as CFArray
            ) {
                CGImageMetadataSetTagWithPath(
                    mutableMeta,
                    nil,
                    "dc:subject" as CFString,
                    subjectTag
                )
            }
        } else {
            CGImageMetadataRemoveTagWithPath(
                mutableMeta,
                nil,
                "dc:subject" as CFString
            )
        }

        let fm = FileManager.default
        let tempURL = url.deletingLastPathComponent()
            .appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString).tmp", isDirectory: false)
        defer {
            if fm.fileExists(atPath: tempURL.path) {
                try? fm.removeItem(at: tempURL)
            }
        }

        guard let destination = CGImageDestinationCreateWithURL(tempURL as CFURL, uti, 1, nil) else {
            throw EmbeddedMetadataError.destinationCreateFailed
        }

        let copyOptions: [CFString: Any] = [
            kCGImageDestinationMergeMetadata: true,
            kCGImageDestinationMetadata: mutableMeta,
        ]

        var cfError: Unmanaged<CFError>?
        let copied = CGImageDestinationCopyImageSource(
            destination,
            source,
            copyOptions as CFDictionary,
            &cfError
        )
        if let err = cfError {
            _ = err.takeRetainedValue()
        }
        guard copied else {
            throw EmbeddedMetadataError.writeFailed
        }

        _ = try fm.replaceItemAt(url, withItemAt: tempURL)

        if let originalModDate {
            try? fm.setAttributes([.modificationDate: originalModDate], ofItemAtPath: url.path)
        }
    }

    /// Writes metadata to original files in the background: embeds into supported raster formats
    /// and writes `.xmp` sidecars for RAW / RAW-paired photos.
    public static func writeMetadataToFiles(
        for photos: [PhotoItem],
        tags: [PhotoTag]
    ) async -> MetadataWriteResult {
        await Task.detached(priority: .userInitiated) {
            let tagLookup = Dictionary(uniqueKeysWithValues: tags.map { ($0.id, $0.name) })
            var embeddedCount = 0
            var sidecarCount = 0
            var failures: [(fileName: String, message: String)] = []

            for photo in photos {
                if Task.isCancelled {
                    break
                }
                guard !photo.toMetadata().isEmpty else {
                    continue
                }

                let tagNames = photo.tagIDs.compactMap { tagLookup[$0] }

                if canEmbedMetadata(url: photo.url) {
                    do {
                        try writeEmbeddedMetadata(
                            to: photo.url,
                            rating: photo.rating,
                            isRejected: photo.isRejected,
                            tagNames: tagNames
                        )
                        embeddedCount += 1
                    } catch {
                        failures.append((fileName: photo.fileName, message: error.localizedDescription))
                    }
                }

                if photo.isRAW || photo.isRAWPaired {
                    do {
                        _ = try XmpService.writeSidecar(for: photo, tags: tags)
                        sidecarCount += 1
                    } catch {
                        let rawName = (photo.pairedRAWURL ?? photo.url).lastPathComponent
                        failures.append((fileName: rawName, message: error.localizedDescription))
                    }
                }
            }

            return MetadataWriteResult(
                embeddedCount: embeddedCount,
                sidecarCount: sidecarCount,
                failures: failures
            )
        }.value
    }

    // MARK: - Private Helpers

    private static func extractKeywords(from value: CFTypeRef) -> [String] {
        if let strings = value as? [String] {
            return strings
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        }

        if let single = value as? String {
            let trimmed = single.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? [] : [trimmed]
        }

        guard let array = value as? [AnyObject] else {
            return []
        }

        let tagTypeID = CGImageMetadataTagGetTypeID()
        var results: [String] = []
        results.reserveCapacity(array.count)

        for element in array {
            if let str = element as? String {
                let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    results.append(trimmed)
                }
            } else if CFGetTypeID(element) == tagTypeID {
                let subTag = unsafeDowncast(element, to: CGImageMetadataTag.self)
                if let subVal = CGImageMetadataTagCopyValue(subTag) as? String {
                    let trimmed = subVal.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        results.append(trimmed)
                    }
                }
            }
        }

        return results
    }

    private static func extractPropertyRating(from properties: [CFString: Any]) -> Int? {
        let dictionaries: [[String: Any]?] = [
            properties[kCGImagePropertyTIFFDictionary] as? [String: Any],
            properties[kCGImagePropertyExifDictionary] as? [String: Any],
        ]

        for dict in dictionaries {
            guard let raw = dict?["Rating"] else { continue }
            if let intVal = raw as? Int {
                return intVal
            }
            if let numVal = raw as? NSNumber {
                return numVal.intValue
            }
            if let strVal = raw as? String,
               let parsed = Int(strVal.trimmingCharacters(in: .whitespacesAndNewlines)) {
                return parsed
            }
        }

        return nil
    }
}
