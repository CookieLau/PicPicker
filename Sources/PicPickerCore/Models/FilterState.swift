import Foundation

/// Filtering mode applied against a photo's star rating.
public enum RatingFilterMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case any
    case atLeast
    case exact
    case unrated

    public var id: String { rawValue }
}

/// Filtering mode applied against a photo's rejected flag.
public enum RejectFilterMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case all
    case excludeRejected
    case onlyRejected

    public var id: String { rawValue }
}

/// Determines whether a photo must contain all selected tags or at least one.
public enum TagMatchMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case all
    case any

    public var id: String { rawValue }
}

/// Available ordering criteria for photo lists.
public enum SortOption: String, Codable, CaseIterable, Identifiable, Sendable {
    case fileName
    case dateModified
    case ratingDescending
    case fileSizeDescending

    public var id: String { rawValue }
}

/// Complete filter and sort configuration for the photo browser.
public struct FilterState: Equatable, Sendable {
    public var ratingMode: RatingFilterMode
    public var ratingValue: Int
    public var rejectMode: RejectFilterMode
    public var selectedTagIDs: Set<UUID>
    public var excludedTagIDs: Set<UUID>
    public var tagMatchMode: TagMatchMode
    public var searchText: String
    public var sortOption: SortOption
    public var sortAscending: Bool

    public init(
        ratingMode: RatingFilterMode = .any,
        ratingValue: Int = 1,
        rejectMode: RejectFilterMode = .all,
        selectedTagIDs: Set<UUID> = [],
        excludedTagIDs: Set<UUID> = [],
        tagMatchMode: TagMatchMode = .all,
        searchText: String = "",
        sortOption: SortOption = .fileName,
        sortAscending: Bool = true
    ) {
        self.ratingMode = ratingMode
        self.ratingValue = min(max(ratingValue, 0), 5)
        self.rejectMode = rejectMode
        self.selectedTagIDs = selectedTagIDs
        self.excludedTagIDs = excludedTagIDs
        self.tagMatchMode = tagMatchMode
        self.searchText = searchText
        self.sortOption = sortOption
        self.sortAscending = sortAscending
    }

    /// Returns `true` if any filtering criterion is currently narrowing the photo list.
    public var isActive: Bool {
        ratingMode != .any
            || rejectMode != .all
            || !selectedTagIDs.isEmpty
            || !excludedTagIDs.isEmpty
            || !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Clears all active filter criteria while preserving the current sort configuration.
    public mutating func reset() {
        ratingMode = .any
        ratingValue = 1
        rejectMode = .all
        selectedTagIDs = []
        excludedTagIDs = []
        tagMatchMode = .all
        searchText = ""
    }

    /// Evaluates whether a single photo satisfies all active filter criteria.
    public func matches(_ photo: PhotoItem) -> Bool {
        switch ratingMode {
        case .any:
            break
        case .atLeast:
            if photo.rating < ratingValue { return false }
        case .exact:
            if photo.rating != ratingValue { return false }
        case .unrated:
            if photo.rating != 0 { return false }
        }

        switch rejectMode {
        case .all:
            break
        case .excludeRejected:
            if photo.isRejected { return false }
        case .onlyRejected:
            if !photo.isRejected { return false }
        }

        if !excludedTagIDs.isEmpty && !photo.tagIDs.isDisjoint(with: excludedTagIDs) {
            return false
        }

        if !selectedTagIDs.isEmpty {
            switch tagMatchMode {
            case .all:
                if !selectedTagIDs.isSubset(of: photo.tagIDs) { return false }
            case .any:
                if selectedTagIDs.isDisjoint(with: photo.tagIDs) { return false }
            }
        }

        let trimmedQuery = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedQuery.isEmpty {
            let matchesName = photo.fileName.localizedCaseInsensitiveContains(trimmedQuery)
            let matchesPath = photo.relativePath.localizedCaseInsensitiveContains(trimmedQuery)
            if !matchesName && !matchesPath {
                return false
            }
        }

        return true
    }

    /// Filters and sorts the given photos according to the current `FilterState`.
    public func apply(to photos: [PhotoItem]) -> [PhotoItem] {
        let filtered = isActive ? photos.filter(matches) : photos
        return filtered.sorted { lhs, rhs in
            compare(lhs, rhs)
        }
    }

    private func compare(_ lhs: PhotoItem, _ rhs: PhotoItem) -> Bool {
        switch sortOption {
        case .fileName:
            let nameOrder = lhs.fileName.localizedStandardCompare(rhs.fileName)
            if nameOrder != .orderedSame {
                return sortAscending ? (nameOrder == .orderedAscending) : (nameOrder == .orderedDescending)
            }
            let pathOrder = lhs.relativePath.localizedStandardCompare(rhs.relativePath)
            return sortAscending ? (pathOrder == .orderedAscending) : (pathOrder == .orderedDescending)

        case .dateModified:
            let lhsDate = lhs.modificationDate ?? lhs.creationDate ?? .distantPast
            let rhsDate = rhs.modificationDate ?? rhs.creationDate ?? .distantPast
            if lhsDate != rhsDate {
                return sortAscending ? (lhsDate < rhsDate) : (lhsDate > rhsDate)
            }
            return lhs.fileName.localizedStandardCompare(rhs.fileName) == .orderedAscending

        case .ratingDescending:
            if lhs.rating != rhs.rating {
                return sortAscending ? (lhs.rating > rhs.rating) : (lhs.rating < rhs.rating)
            }
            return lhs.fileName.localizedStandardCompare(rhs.fileName) == .orderedAscending

        case .fileSizeDescending:
            if lhs.fileSize != rhs.fileSize {
                return sortAscending ? (lhs.fileSize > rhs.fileSize) : (lhs.fileSize < rhs.fileSize)
            }
            return lhs.fileName.localizedStandardCompare(rhs.fileName) == .orderedAscending
        }
    }
}
