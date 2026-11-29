import Foundation

/// EXIF and image technical metadata extracted from a photo file.
public struct PhotoExif: Codable, Hashable, Sendable {
    public var cameraMake: String?
    public var cameraModel: String?
    public var lensModel: String?
    public var focalLength: String?
    public var aperture: String?
    public var shutterSpeed: String?
    public var iso: String?
    public var dateTaken: Date?
    public var pixelWidth: Int?
    public var pixelHeight: Int?
    public var colorProfile: String?

    public init(
        cameraMake: String? = nil,
        cameraModel: String? = nil,
        lensModel: String? = nil,
        focalLength: String? = nil,
        aperture: String? = nil,
        shutterSpeed: String? = nil,
        iso: String? = nil,
        dateTaken: Date? = nil,
        pixelWidth: Int? = nil,
        pixelHeight: Int? = nil,
        colorProfile: String? = nil
    ) {
        self.cameraMake = cameraMake
        self.cameraModel = cameraModel
        self.lensModel = lensModel
        self.focalLength = focalLength
        self.aperture = aperture
        self.shutterSpeed = shutterSpeed
        self.iso = iso
        self.dateTaken = dateTaken
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.colorProfile = colorProfile
    }

    /// Formatted pixel dimensions such as `"6000 × 4000"`, or `nil` when unavailable.
    public var resolutionText: String? {
        guard let width = pixelWidth, let height = pixelHeight, width > 0, height > 0 else {
            return nil
        }
        return "\(width) × \(height)"
    }

    /// Concise single-line exposure summary combining focal length, aperture, shutter speed, and ISO.
    public var exposureSummary: String {
        var components: [String] = []

        if let focalLength = focalLength?.trimmingCharacters(in: .whitespacesAndNewlines), !focalLength.isEmpty {
            components.append(focalLength)
        }
        if let aperture = aperture?.trimmingCharacters(in: .whitespacesAndNewlines), !aperture.isEmpty {
            components.append(aperture)
        }
        if let shutterSpeed = shutterSpeed?.trimmingCharacters(in: .whitespacesAndNewlines), !shutterSpeed.isEmpty {
            components.append(shutterSpeed)
        }
        if let iso = iso?.trimmingCharacters(in: .whitespacesAndNewlines), !iso.isEmpty {
            if iso.uppercased().hasPrefix("ISO") {
                components.append(iso)
            } else {
                components.append("ISO \(iso)")
            }
        }

        return components.joined(separator: " · ")
    }
}

/// Persisted user culling metadata associated with a single photo.
public struct PhotoMetadata: Codable, Hashable, Sendable {
    public var rating: Int {
        didSet {
            let clamped = Self.clampRating(rating)
            if rating != clamped {
                rating = clamped
            }
        }
    }
    public var isRejected: Bool
    public var tagIDs: Set<UUID>
    public var updatedAt: Date

    public init(
        rating: Int = 0,
        isRejected: Bool = false,
        tagIDs: Set<UUID> = [],
        updatedAt: Date = Date()
    ) {
        self.rating = Self.clampRating(rating)
        self.isRejected = isRejected
        self.tagIDs = tagIDs
        self.updatedAt = updatedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rawRating = try container.decodeIfPresent(Int.self, forKey: .rating) ?? 0
        self.rating = Self.clampRating(rawRating)
        self.isRejected = try container.decodeIfPresent(Bool.self, forKey: .isRejected) ?? false
        self.tagIDs = try container.decodeIfPresent(Set<UUID>.self, forKey: .tagIDs) ?? []
        self.updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }

    /// Returns `true` when no rating, rejection flag, or tags are assigned.
    public var isEmpty: Bool {
        rating == 0 && !isRejected && tagIDs.isEmpty
    }

    private static func clampRating(_ value: Int) -> Int {
        min(max(value, 0), 5)
    }
}

/// Represents a photo discovered in the active folder along with its culling state.
public struct PhotoItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let url: URL
    public let fileName: String
    public let relativePath: String
    public let fileExtension: String
    public let fileSize: Int64
    public let creationDate: Date?
    public let modificationDate: Date?
    public let isRAW: Bool

    public var pairedRAWURL: URL? = nil
    public var pairedRAWRelativePath: String? = nil
    public var pairedRAWFileExtension: String? = nil
    public var pairedRAWFileSize: Int64 = 0

    public var rating: Int {
        didSet {
            let clamped = min(max(rating, 0), 5)
            if rating != clamped {
                rating = clamped
            }
        }
    }
    public var isRejected: Bool
    public var tagIDs: Set<UUID>

    public init(
        id: String? = nil,
        url: URL,
        fileName: String,
        relativePath: String,
        fileExtension: String,
        fileSize: Int64,
        creationDate: Date? = nil,
        modificationDate: Date? = nil,
        isRAW: Bool = false,
        rating: Int = 0,
        isRejected: Bool = false,
        tagIDs: Set<UUID> = [],
        pairedRAWURL: URL? = nil,
        pairedRAWRelativePath: String? = nil,
        pairedRAWFileExtension: String? = nil,
        pairedRAWFileSize: Int64 = 0
    ) {
        self.id = id ?? relativePath
        self.url = url
        self.fileName = fileName
        self.relativePath = relativePath
        self.fileExtension = fileExtension
        self.fileSize = fileSize
        self.creationDate = creationDate
        self.modificationDate = modificationDate
        self.isRAW = isRAW
        self.rating = min(max(rating, 0), 5)
        self.isRejected = isRejected
        self.tagIDs = tagIDs
        self.pairedRAWURL = pairedRAWURL
        self.pairedRAWRelativePath = pairedRAWRelativePath
        self.pairedRAWFileExtension = pairedRAWFileExtension
        self.pairedRAWFileSize = pairedRAWFileSize
    }

    /// Returns `true` when this photo is a display companion paired with a RAW file.
    public var isRAWPaired: Bool {
        pairedRAWURL != nil
    }

    /// Combined byte size of the primary file and any paired RAW file.
    public var totalFileSize: Int64 {
        fileSize + pairedRAWFileSize
    }

    /// Human-readable combined file size string formatted with standard macOS file byte counts.
    public var formattedTotalFileSize: String {
        ByteCountFormatter.string(fromByteCount: totalFileSize, countStyle: .file)
    }

    /// All underlying file URLs associated with this photo item (primary plus paired RAW if present).
    public var allURLs: [URL] {
        if let pairedRAWURL {
            return [url, pairedRAWURL]
        }
        return [url]
    }

    /// Compact format badge label for display in thumbnails and inspector (e.g. `"RAW+JPG"`, `"ARW"`, or `nil`).
    public var badgeLabel: String? {
        if isRAWPaired {
            return "RAW+\(fileExtension.uppercased())"
        }
        if isRAW {
            return fileExtension.uppercased()
        }
        return nil
    }

    /// Returns `true` when the photo has a star rating between 1 and 5.
    public var isRated: Bool {
        rating > 0
    }

    /// Human-readable file size string formatted with standard macOS file byte counts.
    public var formattedFileSize: String {
        ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }

    /// Creates a `PhotoMetadata` snapshot representing the photo's current culling state.
    public func toMetadata() -> PhotoMetadata {
        PhotoMetadata(
            rating: rating,
            isRejected: isRejected,
            tagIDs: tagIDs,
            updatedAt: Date()
        )
    }
}
