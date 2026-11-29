import Foundation

public enum FolderScannerError: Error, LocalizedError, Equatable, Sendable {
    case notADirectory
    case accessDenied

    public var errorDescription: String? {
        switch self {
        case .notADirectory:
            return "The selected path is not a valid directory."
        case .accessDenied:
            return "Permission denied when reading the selected folder."
        }
    }
}

/// Scans a local directory for supported image and RAW files using lightweight filesystem metadata only.
public enum FolderScanner {
    public static let standardExtensions: Set<String> = [
        "jpg", "jpeg", "png", "heic", "heif", "webp", "tif", "tiff", "gif", "bmp"
    ]

    public static let rawExtensions: Set<String> = [
        "dng", "cr2", "cr3", "nef", "arw", "raf", "orf", "rw2", "pef", "srw"
    ]

    public static let supportedExtensions: Set<String> = standardExtensions.union(rawExtensions)

    private static let companionExtensions: Set<String> = ["jpg", "jpeg", "heic", "heif"]

    private struct PairKey: Hashable {
        let parentRelativeDir: String
        let stemLowercased: String
    }

    public static func scan(
        folderURL: URL,
        includeSubfolders: Bool = false,
        pairRAWWithJPEG: Bool = true
    ) async throws -> [PhotoItem] {
        try await Task.detached(priority: .userInitiated) {
            try scanSync(
                folderURL: folderURL,
                includeSubfolders: includeSubfolders,
                pairRAWWithJPEG: pairRAWWithJPEG
            )
        }.value
    }

    private static func scanSync(
        folderURL: URL,
        includeSubfolders: Bool,
        pairRAWWithJPEG: Bool
    ) throws -> [PhotoItem] {
        let fm = FileManager.default
        let resolvedRoot = folderURL.standardizedFileURL.resolvingSymlinksInPath()

        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: resolvedRoot.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw FolderScannerError.notADirectory
        }

        guard fm.isReadableFile(atPath: resolvedRoot.path) else {
            throw FolderScannerError.accessDenied
        }

        let resourceKeys: Set<URLResourceKey> = [
            .fileSizeKey,
            .creationDateKey,
            .contentModificationDateKey,
            .isRegularFileKey
        ]

        var options: FileManager.DirectoryEnumerationOptions = [
            .skipsHiddenFiles,
            .skipsPackageDescendants
        ]
        if !includeSubfolders {
            options.insert(.skipsSubdirectoryDescendants)
        }

        var accessError: Error?
        guard let enumerator = fm.enumerator(
            at: resolvedRoot,
            includingPropertiesForKeys: Array(resourceKeys),
            options: options,
            errorHandler: { url, error in
                if url.standardizedFileURL.resolvingSymlinksInPath() == resolvedRoot {
                    accessError = error
                    return false
                }
                return true
            }
        ) else {
            throw FolderScannerError.accessDenied
        }

        let rootPrefix = resolvedRoot.path.hasSuffix("/") ? resolvedRoot.path : resolvedRoot.path + "/"
        var items: [PhotoItem] = []

        while let candidate = enumerator.nextObject() as? URL {
            if Task.isCancelled {
                break
            }

            let fileName = candidate.lastPathComponent
            if fileName.hasPrefix(".") {
                continue
            }

            let ext = candidate.pathExtension.lowercased()
            guard !ext.isEmpty, supportedExtensions.contains(ext) else {
                continue
            }

            guard let values = try? candidate.resourceValues(forKeys: resourceKeys),
                  values.isRegularFile == true else {
                continue
            }

            let resolvedFile = candidate.standardizedFileURL.resolvingSymlinksInPath()
            let relativePath: String
            if resolvedFile.path.hasPrefix(rootPrefix) {
                relativePath = String(resolvedFile.path.dropFirst(rootPrefix.count))
            } else {
                relativePath = fileName
            }

            let item = PhotoItem(
                id: relativePath,
                url: candidate.standardizedFileURL,
                fileName: fileName,
                relativePath: relativePath,
                fileExtension: ext,
                fileSize: Int64(values.fileSize ?? 0),
                creationDate: values.creationDate,
                modificationDate: values.contentModificationDate,
                isRAW: rawExtensions.contains(ext),
                rating: 0,
                isRejected: false,
                tagIDs: []
            )
            items.append(item)
        }

        if let accessError {
            let nsError = accessError as NSError
            if nsError.domain == NSCocoaErrorDomain &&
                (nsError.code == NSFileReadNoPermissionError || nsError.code == NSFileNoSuchFileError) {
                throw FolderScannerError.accessDenied
            }
        }

        if pairRAWWithJPEG {
            items = pairRAWAndCompanionItems(items)
        }

        items.sort { lhs, rhs in
            lhs.relativePath.localizedStandardCompare(rhs.relativePath) == .orderedAscending
        }
        return items
    }

    private static func pairRAWAndCompanionItems(_ items: [PhotoItem]) -> [PhotoItem] {
        var groups: [PairKey: [PhotoItem]] = [:]
        var orderedKeys: [PairKey] = []

        for item in items {
            let parentDir = (item.relativePath as NSString).deletingLastPathComponent
            let lastComponent = (item.relativePath as NSString).lastPathComponent
            let stemLowercased = (lastComponent as NSString).deletingPathExtension.lowercased()
            let key = PairKey(parentRelativeDir: parentDir, stemLowercased: stemLowercased)
            if groups[key] == nil {
                orderedKeys.append(key)
            }
            groups[key, default: []].append(item)
        }

        var result: [PhotoItem] = []
        result.reserveCapacity(items.count)

        for key in orderedKeys {
            guard let group = groups[key] else { continue }
            let rawItems = group.filter(\.isRAW)
            let companionItems = group.filter { companionExtensions.contains($0.fileExtension) }

            if rawItems.count == 1,
               companionItems.count == 1,
               let raw = rawItems.first,
               var companion = companionItems.first {
                companion.pairedRAWURL = raw.url
                companion.pairedRAWRelativePath = raw.relativePath
                companion.pairedRAWFileExtension = raw.fileExtension
                companion.pairedRAWFileSize = raw.fileSize
                result.append(companion)

                for other in group where other.id != raw.id && other.id != companion.id {
                    result.append(other)
                }
            } else {
                result.append(contentsOf: group)
            }
        }

        return result
    }
}
