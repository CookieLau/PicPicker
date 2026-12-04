import Foundation

/// Controls which file variants are included when exporting photos.
public enum ExportFileMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case both
    case jpegOnly
    case rawOnly

    public var id: String { rawValue }
}

/// Controls whether exported files are copied or moved to the destination.
public enum ExportOperation: String, Codable, CaseIterable, Identifiable, Sendable {
    case copy
    case move

    public var id: String { rawValue }
}

/// Configuration options for batch photo export.
public struct ExportOptions: Sendable {
    public var destinationURL: URL
    public var fileMode: ExportFileMode
    public var operation: ExportOperation
    public var organizeByRating: Bool
    public var embedMetadata: Bool

    public init(
        destinationURL: URL,
        fileMode: ExportFileMode = .both,
        operation: ExportOperation = .copy,
        organizeByRating: Bool = false,
        embedMetadata: Bool = false
    ) {
        self.destinationURL = destinationURL
        self.fileMode = fileMode
        self.operation = operation
        self.organizeByRating = organizeByRating
        self.embedMetadata = embedMetadata
    }
}

/// Summary outcome of a batch photo export operation.
public struct ExportResult: Sendable {
    public let exportedFileCount: Int
    public let skippedPhotoCount: Int
    public let totalBytes: Int64
    public let failures: [(fileName: String, message: String)]

    public init(
        exportedFileCount: Int,
        skippedPhotoCount: Int,
        totalBytes: Int64,
        failures: [(fileName: String, message: String)]
    ) {
        self.exportedFileCount = exportedFileCount
        self.skippedPhotoCount = skippedPhotoCount
        self.totalBytes = totalBytes
        self.failures = failures
    }
}

/// Copies or moves selected/filtered photos to a target directory with optional rating subfolders.
public enum ExportService {
    /// Resolves file URLs suitable for native macOS sharing (AirDrop, Messages, Mail, Photos, etc.).
    ///
    /// When `fileMode` is `nil`, uses the smart share default: the compatible companion JPEG/HEIC
    /// for RAW+JPEG pairs (avoiding huge RAW transfers over AirDrop) and the primary URL for
    /// standalone photos (including standalone RAWs).
    public static func shareURLs(
        for photos: [PhotoItem],
        fileMode: ExportFileMode? = nil
    ) -> [URL] {
        if let fileMode {
            return resolveFiles(for: photos, fileMode: fileMode).items.map(\.url)
        }
        return photos.map(\.url)
    }

    /// Resolves the concrete files to export for a set of photos under the chosen file mode.
    public static func resolveFiles(
        for photos: [PhotoItem],
        fileMode: ExportFileMode
    ) -> (items: [(photo: PhotoItem, url: URL, fileSize: Int64)], skippedPhotos: Int) {
        var resolved: [(photo: PhotoItem, url: URL, fileSize: Int64)] = []
        var skippedPhotos = 0

        for photo in photos {
            switch fileMode {
            case .both:
                resolved.append((photo: photo, url: photo.url, fileSize: photo.fileSize))
                if let pairedRAWURL = photo.pairedRAWURL {
                    resolved.append((photo: photo, url: pairedRAWURL, fileSize: photo.pairedRAWFileSize))
                }

            case .jpegOnly:
                if photo.isRAWPaired || !photo.isRAW {
                    resolved.append((photo: photo, url: photo.url, fileSize: photo.fileSize))
                } else {
                    skippedPhotos += 1
                }

            case .rawOnly:
                if let pairedRAWURL = photo.pairedRAWURL {
                    resolved.append((photo: photo, url: pairedRAWURL, fileSize: photo.pairedRAWFileSize))
                } else if photo.isRAW {
                    resolved.append((photo: photo, url: photo.url, fileSize: photo.fileSize))
                } else {
                    skippedPhotos += 1
                }
            }
        }

        return (items: resolved, skippedPhotos: skippedPhotos)
    }

    /// Exports the provided photos according to `options`, resolving filename collisions safely.
    public static func export(
        photos: [PhotoItem],
        options: ExportOptions,
        tags: [PhotoTag] = []
    ) async -> ExportResult {
        await Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            let plan = resolveFiles(for: photos, fileMode: options.fileMode)
            let tagLookup = Dictionary(uniqueKeysWithValues: tags.map { ($0.id, $0.name) })

            var exportedFileCount = 0
            var totalBytes: Int64 = 0
            var failures: [(fileName: String, message: String)] = []

            do {
                try fm.createDirectory(at: options.destinationURL, withIntermediateDirectories: true)
            } catch {
                return ExportResult(
                    exportedFileCount: 0,
                    skippedPhotoCount: plan.skippedPhotos,
                    totalBytes: 0,
                    failures: [(fileName: options.destinationURL.lastPathComponent, message: error.localizedDescription)]
                )
            }

            for entry in plan.items {
                if Task.isCancelled {
                    break
                }

                let targetDir: URL
                if options.organizeByRating {
                    let folderName = entry.photo.rating > 0 ? "\(entry.photo.rating)_Stars" : "Unrated"
                    targetDir = options.destinationURL.appendingPathComponent(folderName, isDirectory: true)
                } else {
                    targetDir = options.destinationURL
                }

                do {
                    if !fm.fileExists(atPath: targetDir.path) {
                        try fm.createDirectory(at: targetDir, withIntermediateDirectories: true)
                    }
                    let targetURL = uniqueDestinationURL(for: entry.url, in: targetDir, fileManager: fm)
                    switch options.operation {
                    case .copy:
                        try fm.copyItem(at: entry.url, to: targetURL)
                    case .move:
                        try fm.moveItem(at: entry.url, to: targetURL)
                    }
                    if options.embedMetadata,
                       EmbeddedMetadataService.canEmbedMetadata(url: targetURL),
                       !entry.photo.toMetadata().isEmpty {
                        let resolvedTagNames = entry.photo.tagIDs.compactMap { tagLookup[$0] }
                        try? EmbeddedMetadataService.writeEmbeddedMetadata(
                            to: targetURL,
                            rating: entry.photo.rating,
                            isRejected: entry.photo.isRejected,
                            tagNames: resolvedTagNames,
                            preserveModificationDate: true
                        )
                    }
                    exportedFileCount += 1
                    totalBytes += max(0, entry.fileSize)
                } catch {
                    failures.append((fileName: entry.url.lastPathComponent, message: error.localizedDescription))
                }
            }

            return ExportResult(
                exportedFileCount: exportedFileCount,
                skippedPhotoCount: plan.skippedPhotos,
                totalBytes: totalBytes,
                failures: failures
            )
        }.value
    }

    private static func uniqueDestinationURL(
        for sourceURL: URL,
        in directory: URL,
        fileManager: FileManager
    ) -> URL {
        let fileName = sourceURL.lastPathComponent
        var candidate = directory.appendingPathComponent(fileName, isDirectory: false)
        guard fileManager.fileExists(atPath: candidate.path) else {
            return candidate
        }

        let baseName = sourceURL.deletingPathExtension().lastPathComponent
        let ext = sourceURL.pathExtension
        var counter = 1

        while fileManager.fileExists(atPath: candidate.path) {
            let nextName = ext.isEmpty ? "\(baseName)_\(counter)" : "\(baseName)_\(counter).\(ext)"
            candidate = directory.appendingPathComponent(nextName, isDirectory: false)
            counter += 1
        }
        return candidate
    }
}
