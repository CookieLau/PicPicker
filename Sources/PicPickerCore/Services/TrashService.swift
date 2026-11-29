import Foundation

/// Outcome of a batch move-to-Trash operation.
public struct TrashResult: Sendable {
    public let trashedIDs: Set<String>
    public let reclaimedBytes: Int64
    public let failures: [(id: String, message: String)]

    public init(
        trashedIDs: Set<String>,
        reclaimedBytes: Int64,
        failures: [(id: String, message: String)]
    ) {
        self.trashedIDs = trashedIDs
        self.reclaimedBytes = reclaimedBytes
        self.failures = failures
    }
}

/// Moves rejected or selected photos safely into the macOS Trash.
public enum TrashService {
    public static func trashPhotos(_ photos: [PhotoItem]) async -> TrashResult {
        await Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            var trashedIDs = Set<String>()
            var reclaimedBytes: Int64 = 0
            var failures: [(id: String, message: String)] = []

            for photo in photos {
                var allSucceeded = true
                var firstErrorMessage: String?

                for fileURL in photo.allURLs {
                    do {
                        try fm.trashItem(at: fileURL, resultingItemURL: nil)
                    } catch {
                        allSucceeded = false
                        if firstErrorMessage == nil {
                            firstErrorMessage = error.localizedDescription
                        }
                    }
                }

                if allSucceeded {
                    trashedIDs.insert(photo.id)
                    reclaimedBytes += max(0, photo.totalFileSize)
                } else {
                    failures.append((id: photo.id, message: firstErrorMessage ?? "Failed to move file to Trash."))
                }
            }

            return TrashResult(
                trashedIDs: trashedIDs,
                reclaimedBytes: reclaimedBytes,
                failures: failures
            )
        }.value
    }

    public static func totalSize(of photos: [PhotoItem]) -> Int64 {
        photos.reduce(into: Int64(0)) { partial, photo in
            partial += max(0, photo.totalFileSize)
        }
    }
}
