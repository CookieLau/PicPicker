import Foundation
import XCTest
@testable import PicPickerCore

final class FilterEngineTests: XCTestCase {
    private let landscapeID = UUID()
    private let personAID = UUID()
    private let personBID = UUID()

    private func makePhoto(
        name: String,
        size: Int64 = 1000,
        rating: Int = 0,
        isRejected: Bool = false,
        tagIDs: Set<UUID> = []
    ) -> PhotoItem {
        PhotoItem(
            id: name,
            url: URL(fileURLWithPath: "/tmp/\(name)"),
            fileName: name,
            relativePath: name,
            fileExtension: (name as NSString).pathExtension.lowercased(),
            fileSize: size,
            rating: rating,
            isRejected: isRejected,
            tagIDs: tagIDs
        )
    }

    private func makeSamplePhotos() -> [PhotoItem] {
        [
            makePhoto(name: "IMG_10.jpg", size: 500, rating: 5, isRejected: false, tagIDs: [landscapeID, personAID]),
            makePhoto(name: "IMG_2.jpg", size: 3000, rating: 3, isRejected: false, tagIDs: [landscapeID]),
            makePhoto(name: "IMG_1.jpg", size: 1500, rating: 0, isRejected: false, tagIDs: [personAID, personBID]),
            makePhoto(name: "Sunset_Beach.JPG", size: 2000, rating: 2, isRejected: true, tagIDs: [personBID]),
        ]
    }

    // MARK: - Rating Filter Modes

    func testRatingFilterModes() {
        let photos = makeSamplePhotos()

        var filter = FilterState(ratingMode: .any)
        XCTAssertEqual(filter.apply(to: photos).count, 4)

        filter = FilterState(ratingMode: .atLeast, ratingValue: 3)
        XCTAssertEqual(Set(filter.apply(to: photos).map(\.fileName)), Set(["IMG_10.jpg", "IMG_2.jpg"]))

        filter = FilterState(ratingMode: .exact, ratingValue: 5)
        XCTAssertEqual(filter.apply(to: photos).map(\.fileName), ["IMG_10.jpg"])

        filter = FilterState(ratingMode: .unrated)
        XCTAssertEqual(filter.apply(to: photos).map(\.fileName), ["IMG_1.jpg"])
    }

    // MARK: - Reject Filter Modes

    func testRejectFilterModes() {
        let photos = makeSamplePhotos()

        var filter = FilterState(rejectMode: .all)
        XCTAssertEqual(filter.apply(to: photos).count, 4)

        filter = FilterState(rejectMode: .excludeRejected)
        XCTAssertEqual(Set(filter.apply(to: photos).map(\.fileName)), Set(["IMG_1.jpg", "IMG_2.jpg", "IMG_10.jpg"]))

        filter = FilterState(rejectMode: .onlyRejected)
        XCTAssertEqual(filter.apply(to: photos).map(\.fileName), ["Sunset_Beach.JPG"])
    }

    // MARK: - Multi-Tag Match Modes & Exclusions

    func testMultiTagAllVsAnyAndExcludedTags() {
        let photos = makeSamplePhotos()

        // AND (.all): must contain both landscapeID and personAID
        let andFilter = FilterState(
            selectedTagIDs: [landscapeID, personAID],
            tagMatchMode: .all
        )
        XCTAssertEqual(andFilter.apply(to: photos).map(\.fileName), ["IMG_10.jpg"])

        // OR (.any): contains either landscapeID or personAID
        let orFilter = FilterState(
            selectedTagIDs: [landscapeID, personAID],
            tagMatchMode: .any
        )
        XCTAssertEqual(Set(orFilter.apply(to: photos).map(\.fileName)), Set(["IMG_10.jpg", "IMG_2.jpg", "IMG_1.jpg"]))

        // Excluded tag: exclude personBID removes IMG_1.jpg and Sunset_Beach.JPG
        let excludedFilter = FilterState(
            selectedTagIDs: [landscapeID, personAID],
            excludedTagIDs: [personBID],
            tagMatchMode: .any
        )
        XCTAssertEqual(Set(excludedFilter.apply(to: photos).map(\.fileName)), Set(["IMG_10.jpg", "IMG_2.jpg"]))
    }

    // MARK: - Search Text

    func testSearchTextCaseInsensitiveFilenameMatching() {
        let photos = makeSamplePhotos()

        let filter = FilterState(searchText: "  sunset_beach ")
        XCTAssertEqual(filter.apply(to: photos).map(\.fileName), ["Sunset_Beach.JPG"])

        let upperFilter = FilterState(searchText: "IMG_")
        XCTAssertEqual(upperFilter.apply(to: photos).count, 3)
    }

    // MARK: - Sorting & Ascending Toggle

    func testSortByFileNameNaturalOrderAndReverse() {
        let photos = [
            makePhoto(name: "IMG_10.jpg"),
            makePhoto(name: "IMG_2.jpg"),
            makePhoto(name: "IMG_1.jpg"),
        ]

        var filter = FilterState(sortOption: .fileName, sortAscending: true)
        XCTAssertEqual(filter.apply(to: photos).map(\.fileName), ["IMG_1.jpg", "IMG_2.jpg", "IMG_10.jpg"])

        filter.sortAscending = false
        XCTAssertEqual(filter.apply(to: photos).map(\.fileName), ["IMG_10.jpg", "IMG_2.jpg", "IMG_1.jpg"])
    }

    func testSortByRatingDescendingAndFileSizeDescending() {
        let photos = makeSamplePhotos()

        var ratingFilter = FilterState(sortOption: .ratingDescending, sortAscending: true)
        XCTAssertEqual(ratingFilter.apply(to: photos).map(\.rating), [5, 3, 2, 0])

        ratingFilter.sortAscending = false
        XCTAssertEqual(ratingFilter.apply(to: photos).map(\.rating), [0, 2, 3, 5])

        var sizeFilter = FilterState(sortOption: .fileSizeDescending, sortAscending: true)
        XCTAssertEqual(sizeFilter.apply(to: photos).map(\.fileSize), [3000, 2000, 1500, 500])

        sizeFilter.sortAscending = false
        XCTAssertEqual(sizeFilter.apply(to: photos).map(\.fileSize), [500, 1500, 2000, 3000])
    }

    // MARK: - Reset & isActive

    func testFilterStateIsActiveAndReset() {
        var filter = FilterState()
        XCTAssertFalse(filter.isActive)

        filter.ratingMode = .atLeast
        filter.ratingValue = 4
        filter.rejectMode = .excludeRejected
        filter.selectedTagIDs = [landscapeID]
        filter.excludedTagIDs = [personBID]
        filter.searchText = "IMG"
        filter.sortOption = .ratingDescending
        filter.sortAscending = false
        XCTAssertTrue(filter.isActive)

        filter.reset()
        XCTAssertFalse(filter.isActive)
        XCTAssertEqual(filter.ratingMode, .any)
        XCTAssertEqual(filter.rejectMode, .all)
        XCTAssertTrue(filter.selectedTagIDs.isEmpty)
        XCTAssertTrue(filter.excludedTagIDs.isEmpty)
        XCTAssertEqual(filter.searchText, "")
        // Sort configuration is preserved across reset()
        XCTAssertEqual(filter.sortOption, .ratingDescending)
        XCTAssertFalse(filter.sortAscending)
    }
}
