import Foundation
import Observation

public enum ViewMode: String, CaseIterable, Identifiable, Sendable {
    case grid
    case loupe
    case compare

    public var id: String { rawValue }
}

public struct HUDMessage: Equatable, Identifiable, Sendable {
    public let id: UUID
    public let icon: String
    public let text: String
    public let accentHex: String?

    public init(id: UUID = UUID(), icon: String, text: String, accentHex: String? = nil) {
        self.id = id
        self.icon = icon
        self.text = text
        self.accentHex = accentHex
    }
}

private struct UndoSnapshot: Sendable {
    let photoID: String
    let previousMetadata: PhotoMetadata
    let newMetadata: PhotoMetadata
}

@Observable
@MainActor
public final class LibraryStore {
    // MARK: - Library Data
    public var currentFolderURL: URL?
    public var allPhotos: [PhotoItem] = []
    public var tags: [PhotoTag] = []
    public var settings: AppSettings
    public var filter: FilterState = FilterState()

    // MARK: - Selection & View State
    public var viewMode: ViewMode = .grid
    public var selectedPhotoID: String?
    public var compareSecondaryPhotoID: String?
    public var showInspector: Bool = true
    public var isScanning: Bool = false
    public var isLoupeZoomed: Bool = false
    public var loupeZoomScale: Double = 1.0

    // MARK: - Sheet / Modal State
    public var showTagManager: Bool = false
    public var showDeleteRejectedSheet: Bool = false
    public var showExportSheet: Bool = false
    public var showHelpManual: Bool = false
    public var showSettings: Bool = false
    public var errorMessage: String?

    // MARK: - Lazy EXIF, Histogram & HUD & Memory
    public var currentExif: PhotoExif?
    public var currentHistogram: HistogramData?
    public var showClippingWarning: Bool = false
    public var hudMessage: HUDMessage?
    public var memoryFootprintText: String = ""

    // MARK: - Dependencies
    public let imagePipeline: ImagePipeline
    public let l10n: LocalizationManager
    private let settingsDirectory: URL?

    // MARK: - Undo / Redo & Debounced Persistence
    private var undoStack: [UndoSnapshot] = []
    private var redoStack: [UndoSnapshot] = []
    private var saveTask: Task<Void, Never>?
    private var settingsSaveTask: Task<Void, Never>?
    private var hudDismissTask: Task<Void, Never>?
    private var exifTask: Task<Void, Never>?
    private var histogramTask: Task<Void, Never>?
    private var embeddedScanTask: Task<Void, Never>?

    public init(
        imagePipeline: ImagePipeline = .shared,
        l10n: LocalizationManager? = nil,
        settingsDirectory: URL? = nil
    ) {
        self.imagePipeline = imagePipeline
        let resolvedL10n = l10n ?? .shared
        self.l10n = resolvedL10n
        self.settingsDirectory = settingsDirectory

        let loadedSettings = MetadataStore.loadSettings(from: settingsDirectory)
        self.settings = loadedSettings
        self.tags = MetadataStore.loadGlobalTags(from: settingsDirectory)
        resolvedL10n.language = loadedSettings.language
        self.imagePipeline.updateCacheLimits(
            thumbnailMB: loadedSettings.thumbnailCacheLimitMB,
            previewMB: loadedSettings.previewCacheLimitMB
        )
        self.memoryFootprintText = MemoryMonitor.currentFootprint().formatted
    }

    // MARK: - Computed Properties
    public var filteredPhotos: [PhotoItem] {
        filter.apply(to: allPhotos)
    }

    public var selectedPhoto: PhotoItem? {
        guard let id = selectedPhotoID else { return nil }
        return allPhotos.first(where: { $0.id == id })
    }

    public var compareSecondaryPhoto: PhotoItem? {
        guard let id = compareSecondaryPhotoID else { return nil }
        return allPhotos.first(where: { $0.id == id })
    }

    public var selectedFilteredIndex: Int? {
        guard let id = selectedPhotoID else { return nil }
        return filteredPhotos.firstIndex(where: { $0.id == id })
    }

    public var rejectedPhotos: [PhotoItem] {
        allPhotos.filter(\.isRejected)
    }

    public var rejectedTotalBytes: Int64 {
        TrashService.totalSize(of: rejectedPhotos)
    }

    public var unratedCount: Int {
        allPhotos.filter { $0.rating == 0 && !$0.isRejected }.count
    }

    public var ratedCount: Int {
        allPhotos.filter { $0.rating > 0 }.count
    }

    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }

    public func countForRating(_ stars: Int) -> Int {
        allPhotos.filter { $0.rating == stars }.count
    }

    public func countForTag(_ tagID: UUID) -> Int {
        allPhotos.filter { $0.tagIDs.contains(tagID) }.count
    }

    // MARK: - Folder Loading
    public func openFolder(_ url: URL) async {
        let previousFolderURL = currentFolderURL
        embeddedScanTask?.cancel()
        exifTask?.cancel()
        histogramTask?.cancel()
        imagePipeline.cancelAllPrefetches()
        imagePipeline.clearAllCaches()
        undoStack.removeAll()
        redoStack.removeAll()

        // Immediately enter workspace with scanning overlay so Welcome screen never appears frozen.
        currentFolderURL = url
        allPhotos = []
        filter.reset()
        selectedPhotoID = nil
        compareSecondaryPhotoID = nil
        currentExif = nil
        currentHistogram = nil
        errorMessage = nil
        isScanning = true

        do {
            var scanned = try await FolderScanner.scan(
                folderURL: url,
                includeSubfolders: settings.scanSubfolders,
                pairRAWWithJPEG: settings.pairRAWWithJPEG
            )
            let catalog = MetadataStore.loadCatalog(for: url)
            var uncatalogedCandidates: [(id: String, url: URL)] = []
            for idx in scanned.indices {
                if let meta = catalog.photos[scanned[idx].id]
                    ?? scanned[idx].pairedRAWRelativePath.flatMap({ catalog.photos[$0] }) {
                    scanned[idx].rating = meta.rating
                    scanned[idx].isRejected = meta.isRejected
                    scanned[idx].tagIDs = meta.tagIDs
                } else {
                    uncatalogedCandidates.append((id: scanned[idx].id, url: scanned[idx].url))
                }
            }

            allPhotos = scanned
            selectedPhotoID = filteredPhotos.first?.id
            compareSecondaryPhotoID = filteredPhotos.dropFirst().first?.id
            recordRecentFolder(url)
            isScanning = false
            refreshExifForSelection()
            prefetchAroundSelection()

            // Hydrate in-camera / embedded stars asynchronously in background so Grid renders immediately.
            if settings.readEmbeddedStarsOnOpen && !uncatalogedCandidates.isEmpty {
                let targetFolder = url
                embeddedScanTask = Task { [weak self] in
                    let embeddedUpdates = await Task.detached(priority: .utility) {
                        var updates: [(id: String, rating: Int, isRejected: Bool)] = []
                        for candidate in uncatalogedCandidates {
                            if Task.isCancelled { break }
                            if let embedded = EmbeddedMetadataService.readEmbeddedMetadata(from: candidate.url),
                               embedded.rating > 0 || embedded.isRejected {
                                updates.append((
                                    id: candidate.id,
                                    rating: embedded.rating,
                                    isRejected: embedded.isRejected
                                ))
                            }
                        }
                        return updates
                    }.value

                    guard !Task.isCancelled, let self, self.currentFolderURL == targetFolder, !embeddedUpdates.isEmpty else {
                        return
                    }
                    let updateMap = Dictionary(uniqueKeysWithValues: embeddedUpdates.map { ($0.id, ($0.rating, $0.isRejected)) })
                    for idx in self.allPhotos.indices {
                        let photo = self.allPhotos[idx]
                        // Only apply if user has not already rated/rejected this photo during the scan.
                        if photo.rating == 0 && !photo.isRejected,
                           let (rating, isRejected) = updateMap[photo.id] {
                            self.allPhotos[idx].rating = rating
                            self.allPhotos[idx].isRejected = isRejected
                        }
                    }
                }
            }
        } catch {
            if allPhotos.isEmpty {
                currentFolderURL = previousFolderURL
            }
            errorMessage = error.localizedDescription
            isScanning = false
        }

        refreshMemoryFootprint()
    }

    public func reloadCurrentFolder() async {
        guard let url = currentFolderURL else { return }
        await openFolder(url)
    }

    // MARK: - Selection & Navigation
    public func selectPhoto(id: String?) {
        selectedPhotoID = id
        isLoupeZoomed = false
        loupeZoomScale = 1.0
        refreshExifForSelection()
        prefetchAroundSelection()
    }

    public func adjustLoupeZoom(by delta: Double) {
        let base = isLoupeZoomed ? max(loupeZoomScale, 2.0) : loupeZoomScale
        let next = min(6.0, max(1.0, base + delta))
        if next <= 1.02 {
            loupeZoomScale = 1.0
            isLoupeZoomed = false
        } else {
            loupeZoomScale = next
            isLoupeZoomed = false
        }
    }

    public func resetLoupeZoom() {
        loupeZoomScale = 1.0
        isLoupeZoomed = false
    }

    /// Reconciles view mode and selection when the user changes active sidebar filters.
    /// Ensures switching to a different subset (e.g. Rejected, Rated, Tag) exits Loupe/Compare
    /// back to Grid view and never leaves a non-matching photo selected.
    public func handleFilterChanged(switchToGrid: Bool = true) {
        if switchToGrid && viewMode != .grid {
            viewMode = .grid
            resetLoupeZoom()
        }

        let currentList = filteredPhotos
        if let selID = selectedPhotoID, currentList.contains(where: { $0.id == selID }) {
            return
        }
        selectPhoto(id: currentList.first?.id)
    }

    public func selectNext() {
        let list = filteredPhotos
        guard !list.isEmpty else { return }
        if let idx = selectedFilteredIndex {
            let nextIdx = min(idx + 1, list.count - 1)
            selectPhoto(id: list[nextIdx].id)
        } else {
            selectPhoto(id: list[0].id)
        }
    }

    public func selectPrevious() {
        let list = filteredPhotos
        guard !list.isEmpty else { return }
        if let idx = selectedFilteredIndex {
            let prevIdx = max(idx - 1, 0)
            selectPhoto(id: list[prevIdx].id)
        } else {
            selectPhoto(id: list[0].id)
        }
    }

    public func swapComparePhotos() {
        let tmp = selectedPhotoID
        selectedPhotoID = compareSecondaryPhotoID
        compareSecondaryPhotoID = tmp
        refreshExifForSelection()
    }

    public func enterCompareMode() {
        viewMode = .compare
        let list = filteredPhotos
        if compareSecondaryPhotoID == nil || compareSecondaryPhotoID == selectedPhotoID {
            if let idx = selectedFilteredIndex, idx + 1 < list.count {
                compareSecondaryPhotoID = list[idx + 1].id
            } else if let idx = selectedFilteredIndex, idx - 1 >= 0 {
                compareSecondaryPhotoID = list[idx - 1].id
            }
        }
    }

    // MARK: - Star Rating (Exclusive + Repeat-to-Clear)
    /// Assigns `stars` (1...5). Pressing the same star again toggles it back to 0 (unrated).
    /// Passing `0` always clears the rating.
    public func toggleRating(_ stars: Int, for photoID: String? = nil) {
        let clamped = max(0, min(5, stars))
        guard let targetID = photoID ?? selectedPhotoID,
              let idx = allPhotos.firstIndex(where: { $0.id == targetID }) else { return }

        let oldMeta = allPhotos[idx].toMetadata()
        let currentRating = allPhotos[idx].rating
        let newRating = (clamped != 0 && currentRating == clamped) ? 0 : clamped

        allPhotos[idx].rating = newRating
        if newRating > 0 && allPhotos[idx].isRejected {
            // Rating a rejected photo implicitly un-rejects it so user intent is clear
            allPhotos[idx].isRejected = false
        }
        let newMeta = allPhotos[idx].toMetadata()
        recordUndo(photoID: targetID, previous: oldMeta, next: newMeta)
        scheduleCatalogSave()

        if newRating == 0 {
            showHUD(icon: "star.slash", text: l10n.t("hud.rating_cleared"))
        } else {
            showHUD(icon: "star.fill", text: l10n.t("hud.rating_set", newRating), accentHex: "#FF9F0A")
            if settings.autoAdvanceAfterRate {
                advanceKeepingFilterAwareness(from: targetID)
            }
        }
    }

    public func promoteRating(for photoID: String? = nil) {
        guard let targetID = photoID ?? selectedPhotoID,
              let idx = allPhotos.firstIndex(where: { $0.id == targetID }) else { return }
        let next = min(5, allPhotos[idx].rating + 1)
        guard next != allPhotos[idx].rating else { return }
        let oldMeta = allPhotos[idx].toMetadata()
        allPhotos[idx].rating = next
        if allPhotos[idx].isRejected { allPhotos[idx].isRejected = false }
        recordUndo(photoID: targetID, previous: oldMeta, next: allPhotos[idx].toMetadata())
        scheduleCatalogSave()
        showHUD(icon: "arrow.up.circle.fill", text: l10n.t("hud.promoted", next), accentHex: "#FF9F0A")
    }

    public func demoteRating(for photoID: String? = nil) {
        guard let targetID = photoID ?? selectedPhotoID,
              let idx = allPhotos.firstIndex(where: { $0.id == targetID }) else { return }
        let next = max(0, allPhotos[idx].rating - 1)
        guard next != allPhotos[idx].rating else { return }
        let oldMeta = allPhotos[idx].toMetadata()
        allPhotos[idx].rating = next
        recordUndo(photoID: targetID, previous: oldMeta, next: allPhotos[idx].toMetadata())
        scheduleCatalogSave()
        let text = next == 0 ? l10n.t("hud.rating_cleared") : l10n.t("hud.demoted", next)
        showHUD(icon: "arrow.down.circle.fill", text: text)
    }

    // MARK: - Reject / Garbage Flag
    public func toggleReject(for photoID: String? = nil) {
        guard let targetID = photoID ?? selectedPhotoID,
              let idx = allPhotos.firstIndex(where: { $0.id == targetID }) else { return }

        let oldMeta = allPhotos[idx].toMetadata()
        allPhotos[idx].isRejected.toggle()
        let isNowRejected = allPhotos[idx].isRejected
        recordUndo(photoID: targetID, previous: oldMeta, next: allPhotos[idx].toMetadata())
        scheduleCatalogSave()

        if isNowRejected {
            showHUD(icon: "xmark.circle.fill", text: l10n.t("hud.rejected"), accentHex: "#FF453A")
            if settings.autoAdvanceAfterReject {
                advanceKeepingFilterAwareness(from: targetID)
            }
        } else {
            showHUD(icon: "arrow.uturn.backward.circle", text: l10n.t("hud.unrejected"))
        }
    }

    public func trashAllRejected() async -> TrashResult {
        let toTrash = rejectedPhotos
        let result = await TrashService.trashPhotos(toTrash)
        if !result.trashedIDs.isEmpty {
            allPhotos.removeAll { result.trashedIDs.contains($0.id) }
            if let sel = selectedPhotoID, result.trashedIDs.contains(sel) {
                selectedPhotoID = filteredPhotos.first?.id
            }
            if let cmp = compareSecondaryPhotoID, result.trashedIDs.contains(cmp) {
                compareSecondaryPhotoID = filteredPhotos.dropFirst().first?.id
            }
            persistCatalogImmediately()
            refreshExifForSelection()
        }
        return result
    }

    // MARK: - Export & Clipping Warning
    public func exportFilteredPhotos(options: ExportOptions) async -> ExportResult {
        let result = await ExportService.export(photos: filteredPhotos, options: options, tags: tags)
        if options.operation == .move && result.exportedFileCount > 0 {
            await reloadCurrentFolder()
        }
        return result
    }

    public func writeMetadataToOriginalFiles() async -> MetadataWriteResult {
        showHUD(
            icon: "arrow.triangle.2.circlepath",
            text: l10n.t("hud.metadata_writing"),
            accentHex: "#0A84FF",
            durationMs: 30_000
        )
        let result = await EmbeddedMetadataService.writeMetadataToFiles(for: filteredPhotos, tags: tags)
        if result.embeddedCount == 0 && result.sidecarCount == 0 && result.failures.isEmpty {
            showHUD(
                icon: "info.circle.fill",
                text: l10n.t("hud.metadata_nothing_to_save"),
                durationMs: 2400
            )
        } else {
            showHUD(
                icon: "checkmark.circle.fill",
                text: l10n.t("hud.metadata_written", result.embeddedCount, result.sidecarCount),
                accentHex: "#34C759",
                durationMs: 2800
            )
        }
        return result
    }

    public func exportXmpSidecarsForFiltered() async -> XmpExportResult {
        let result = await XmpService.exportSidecars(for: filteredPhotos, tags: tags)
        showHUD(
            icon: "checkmark.circle.fill",
            text: l10n.t("hud.xmp_exported", result.writtenCount),
            accentHex: "#34C759",
            durationMs: 2600
        )
        return result
    }

    public func toggleClippingWarning() {
        showClippingWarning.toggle()
        if showClippingWarning {
            showHUD(
                icon: "sun.max.trianglebadge.exclamationmark",
                text: l10n.t("hud.clipping_on"),
                accentHex: "#FF453A"
            )
        } else {
            showHUD(icon: "sun.max", text: l10n.t("hud.clipping_off"))
        }
    }

    // MARK: - Tags & Custom Shortcuts
    public func toggleTag(_ tagID: UUID, for photoID: String? = nil) {
        guard let targetID = photoID ?? selectedPhotoID,
              let idx = allPhotos.firstIndex(where: { $0.id == targetID }),
              let tag = tags.first(where: { $0.id == tagID }) else { return }

        let oldMeta = allPhotos[idx].toMetadata()
        let added: Bool
        if allPhotos[idx].tagIDs.contains(tagID) {
            allPhotos[idx].tagIDs.remove(tagID)
            added = false
        } else {
            allPhotos[idx].tagIDs.insert(tagID)
            added = true
        }
        recordUndo(photoID: targetID, previous: oldMeta, next: allPhotos[idx].toMetadata())
        scheduleCatalogSave()

        if added {
            showHUD(icon: "tag.fill", text: l10n.t("hud.tag_added", tag.name), accentHex: tag.colorHex)
        } else {
            showHUD(icon: "tag.slash", text: l10n.t("hud.tag_removed", tag.name))
        }
    }

    /// Handles a single lowercase key press; returns true if matched to a custom tag shortcut.
    @discardableResult
    public func handleCustomTagShortcut(_ key: String) -> Bool {
        guard let normalized = ShortcutValidator.normalize(key),
              let tag = tags.first(where: { $0.shortcutKey == normalized }) else {
            return false
        }
        toggleTag(tag.id)
        return true
    }

    @discardableResult
    public func addTag(name: String, category: TagCategory, colorHex: String, shortcutKey: String?) -> ShortcutValidationResult {
        let validation = ShortcutValidator.validate(shortcutKey, forTagID: nil, existingTags: tags)
        switch validation {
        case .valid, .empty:
            let newTag = PhotoTag(
                name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                category: category,
                colorHex: colorHex,
                shortcutKey: ShortcutValidator.normalize(shortcutKey)
            )
            tags.append(newTag)
            saveGlobalTags()
            return validation
        default:
            return validation
        }
    }

    @discardableResult
    public func updateTag(_ updated: PhotoTag) -> ShortcutValidationResult {
        let validation = ShortcutValidator.validate(updated.shortcutKey, forTagID: updated.id, existingTags: tags)
        switch validation {
        case .valid, .empty:
            if let idx = tags.firstIndex(where: { $0.id == updated.id }) {
                var clean = updated
                clean.name = updated.name.trimmingCharacters(in: .whitespacesAndNewlines)
                clean.shortcutKey = ShortcutValidator.normalize(updated.shortcutKey)
                tags[idx] = clean
                saveGlobalTags()
            }
            return validation
        default:
            return validation
        }
    }

    public func deleteTag(_ tagID: UUID) {
        tags.removeAll { $0.id == tagID }
        filter.selectedTagIDs.remove(tagID)
        filter.excludedTagIDs.remove(tagID)
        for idx in allPhotos.indices {
            allPhotos[idx].tagIDs.remove(tagID)
        }
        saveGlobalTags()
        scheduleCatalogSave()
    }

    // MARK: - Undo / Redo
    public func undo() {
        guard let snapshot = undoStack.popLast(),
              let idx = allPhotos.firstIndex(where: { $0.id == snapshot.photoID }) else { return }
        allPhotos[idx].rating = snapshot.previousMetadata.rating
        allPhotos[idx].isRejected = snapshot.previousMetadata.isRejected
        allPhotos[idx].tagIDs = snapshot.previousMetadata.tagIDs
        redoStack.append(snapshot)
        scheduleCatalogSave()
        showHUD(icon: "arrow.uturn.backward", text: l10n.t("hud.undo"))
    }

    public func redo() {
        guard let snapshot = redoStack.popLast(),
              let idx = allPhotos.firstIndex(where: { $0.id == snapshot.photoID }) else { return }
        allPhotos[idx].rating = snapshot.newMetadata.rating
        allPhotos[idx].isRejected = snapshot.newMetadata.isRejected
        allPhotos[idx].tagIDs = snapshot.newMetadata.tagIDs
        undoStack.append(snapshot)
        scheduleCatalogSave()
        showHUD(icon: "arrow.uturn.forward", text: l10n.t("hud.redo"))
    }

    // MARK: - Settings & Memory
    public func updateSettings(_ transform: (inout AppSettings) -> Void) {
        let oldThumb = settings.thumbnailCacheLimitMB
        let oldPreview = settings.previewCacheLimitMB
        let oldLang = settings.language
        transform(&settings)
        if settings.language != oldLang {
            l10n.language = settings.language
        }
        if settings.thumbnailCacheLimitMB != oldThumb || settings.previewCacheLimitMB != oldPreview {
            imagePipeline.updateCacheLimits(
                thumbnailMB: settings.thumbnailCacheLimitMB,
                previewMB: settings.previewCacheLimitMB
            )
        }
        try? MetadataStore.saveSettings(settings, to: settingsDirectory)
    }

    public func clearImageCaches() {
        imagePipeline.clearAllCaches()
        refreshMemoryFootprint()
        showHUD(icon: "checkmark.circle.fill", text: l10n.t("hud.cache_cleared"), accentHex: "#34C759", durationMs: 2000)
    }

    public func clearRecentFolders() {
        updateSettings { $0.recentFolders.removeAll() }
    }

    /// Smoothly adjusts grid thumbnail size (clamped 110...320) with debounced settings persistence.
    public func adjustThumbnailSize(by delta: Double) {
        let clamped = min(320.0, max(110.0, settings.thumbnailSize + delta))
        guard abs(clamped - settings.thumbnailSize) > 0.01 else { return }
        settings.thumbnailSize = clamped
        settingsSaveTask?.cancel()
        settingsSaveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled, let self else { return }
            try? MetadataStore.saveSettings(self.settings, to: self.settingsDirectory)
        }
    }

    public func refreshMemoryFootprint() {
        memoryFootprintText = MemoryMonitor.currentFootprint().formatted
    }

    // MARK: - Private Helpers
    private func advanceKeepingFilterAwareness(from photoID: String) {
        let list = filteredPhotos
        if let idx = list.firstIndex(where: { $0.id == photoID }) {
            if idx + 1 < list.count {
                selectPhoto(id: list[idx + 1].id)
            }
        } else if let first = list.first {
            selectPhoto(id: first.id)
        }
    }

    private func recordUndo(photoID: String, previous: PhotoMetadata, next: PhotoMetadata) {
        guard previous != next else { return }
        undoStack.append(UndoSnapshot(photoID: photoID, previousMetadata: previous, newMetadata: next))
        if undoStack.count > 100 {
            undoStack.removeFirst()
        }
        redoStack.removeAll()
    }

    private func scheduleCatalogSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            self?.persistCatalogImmediately()
        }
    }

    public func persistCatalogImmediately() {
        guard let folderURL = currentFolderURL else { return }
        var dict: [String: PhotoMetadata] = [:]
        for photo in allPhotos {
            let meta = photo.toMetadata()
            if !meta.isEmpty {
                dict[photo.id] = meta
                if let rawRel = photo.pairedRAWRelativePath {
                    dict[rawRel] = meta
                }
            }
        }
        let catalog = FolderCatalog(version: 1, photos: dict, updatedAt: Date())
        try? MetadataStore.saveCatalog(catalog, for: folderURL)
    }

    private func saveGlobalTags() {
        try? MetadataStore.saveGlobalTags(tags, to: settingsDirectory)
    }

    private func recordRecentFolder(_ url: URL) {
        let path = url.path
        updateSettings { s in
            s.recentFolders.removeAll { $0 == path }
            s.recentFolders.insert(path, at: 0)
            if s.recentFolders.count > 8 {
                s.recentFolders = Array(s.recentFolders.prefix(8))
            }
        }
    }

    private func refreshExifForSelection() {
        exifTask?.cancel()
        refreshHistogramForSelection()
        guard let photo = selectedPhoto else {
            currentExif = nil
            return
        }
        let primaryURL = photo.pairedRAWURL ?? photo.url
        let fallbackURL = photo.pairedRAWURL != nil ? photo.url : nil
        exifTask = Task { [weak self] in
            var exif = await ExifReader.read(from: primaryURL)
            if exif.cameraModel == nil && exif.pixelWidth == nil, let fallbackURL {
                exif = await ExifReader.read(from: fallbackURL)
            }
            guard !Task.isCancelled else { return }
            self?.currentExif = exif
        }
    }

    private func refreshHistogramForSelection() {
        histogramTask?.cancel()
        guard let photo = selectedPhoto else {
            currentHistogram = nil
            return
        }
        let fastURL = photo.url
        histogramTask = Task { [weak self] in
            let histogram = await HistogramAnalyzer.compute(from: fastURL)
            guard !Task.isCancelled else { return }
            self?.currentHistogram = histogram
        }
    }

    private func prefetchAroundSelection() {
        guard viewMode == .loupe || viewMode == .compare,
              let idx = selectedFilteredIndex else { return }
        let list = filteredPhotos
        let lower = max(0, idx - 1)
        let upper = min(list.count - 1, idx + 2)
        guard lower <= upper else { return }
        let urls = (lower...upper).map { list[$0].url }
        imagePipeline.prefetch(urls: urls, maxPixelSize: 2200, isPreview: true)
    }

    private func showHUD(icon: String, text: String, accentHex: String? = nil, durationMs: Int = 1100) {
        hudDismissTask?.cancel()
        hudMessage = HUDMessage(icon: icon, text: text, accentHex: accentHex)
        hudDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(durationMs))
            guard !Task.isCancelled else { return }
            self?.hudMessage = nil
        }
    }
}
