import AppKit
import Foundation
import ImageIO

/// High-performance, memory-bounded image decoding and caching pipeline.
///
/// Uses `ImageIO` thumbnail downsampling (`CGImageSourceCreateThumbnailAtIndex`) so raw/high-megapixel
/// photos are never decoded at full resolution unless explicitly requested via `fullResolution(for:)`.
public final class ImagePipeline: @unchecked Sendable {
    public static let shared = ImagePipeline()

    private struct PrefetchKey: Hashable {
        let url: URL
        let isPreview: Bool
    }

    private let thumbnailCache = NSCache<NSString, NSImage>()
    private let previewCache = NSCache<NSString, NSImage>()

    private let fullResLock = NSLock()
    private var fullResCache: (url: URL, image: NSImage)?

    private let decodeOperationQueue: OperationQueue

    @MainActor
    private var inFlightThumbnails: [NSString: Task<Void, Never>] = [:]
    @MainActor
    private var inFlightPreviews: [NSString: Task<Void, Never>] = [:]

    private let prefetchLock = NSLock()
    private var prefetchTasks: [PrefetchKey: Task<Void, Never>] = [:]

    private let memoryPressureSource: DispatchSourceMemoryPressure

    public init(thumbnailCacheLimitMB: Int = 80, previewCacheLimitMB: Int = 150) {
        let queue = OperationQueue()
        queue.name = "com.picpicker.image-decode"
        queue.qualityOfService = .userInitiated
        queue.maxConcurrentOperationCount = max(4, min(6, ProcessInfo.processInfo.activeProcessorCount))
        self.decodeOperationQueue = queue

        thumbnailCache.name = "com.picpicker.cache.thumbnails"
        previewCache.name = "com.picpicker.cache.previews"
        thumbnailCache.totalCostLimit = max(1, thumbnailCacheLimitMB) * 1024 * 1024
        previewCache.totalCostLimit = max(1, previewCacheLimitMB) * 1024 * 1024

        let source = DispatchSource.makeMemoryPressureSource(
            eventMask: [.warning, .critical],
            queue: .global(qos: .utility)
        )
        self.memoryPressureSource = source
        source.setEventHandler { [weak self] in
            self?.clearAllCaches()
        }
        source.resume()
    }

    deinit {
        memoryPressureSource.cancel()
        cancelAllPrefetches()
    }

    // MARK: - Cache Configuration

    public func updateCacheLimits(thumbnailMB: Int, previewMB: Int) {
        thumbnailCache.totalCostLimit = max(1, thumbnailMB) * 1024 * 1024
        previewCache.totalCostLimit = max(1, previewMB) * 1024 * 1024
    }

    public func clearAllCaches() {
        thumbnailCache.removeAllObjects()
        previewCache.removeAllObjects()

        fullResLock.lock()
        fullResCache = nil
        fullResLock.unlock()
    }

    // MARK: - Image Loading

    /// Synchronous zero-latency cache lookup for already-decoded thumbnails/previews.
    @MainActor
    public func cachedImage(for url: URL, maxPixelSize: Int, isPreview: Bool = false) -> NSImage? {
        guard maxPixelSize > 0 else { return nil }
        let key = cacheKey(for: url, maxPixelSize: maxPixelSize)
        return isPreview ? previewCache.object(forKey: key) : thumbnailCache.object(forKey: key)
    }

    @MainActor
    public func thumbnail(for url: URL, maxPixelSize: Int = 360) async -> NSImage? {
        guard maxPixelSize > 0 else { return nil }
        let key = cacheKey(for: url, maxPixelSize: maxPixelSize)
        if let cached = thumbnailCache.object(forKey: key) {
            return cached
        }
        if Task.isCancelled { return nil }

        if let existing = inFlightThumbnails[key] {
            await existing.value
            return thumbnailCache.object(forKey: key)
        }

        let task = Task<Void, Never> { @MainActor [weak self] in
            guard let self else { return }
            let decoded: (cgImage: CGImage, byteCost: Int)? = await self.performDecode { [self] isCancelled in
                guard !isCancelled() else { return nil }
                let result = self.decodeDownsampled(url: url, maxPixelSize: maxPixelSize, isThumbnail: true)
                guard !isCancelled() else { return nil }
                return result
            }
            self.inFlightThumbnails.removeValue(forKey: key)
            guard let decoded, !Task.isCancelled else { return }
            let image = NSImage(
                cgImage: decoded.cgImage,
                size: NSSize(width: decoded.cgImage.width, height: decoded.cgImage.height)
            )
            self.thumbnailCache.setObject(image, forKey: key, cost: decoded.byteCost)
        }
        inFlightThumbnails[key] = task

        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
        return thumbnailCache.object(forKey: key)
    }

    @MainActor
    public func preview(for url: URL, maxPixelSize: Int = 2400) async -> NSImage? {
        guard maxPixelSize > 0 else { return nil }
        let key = cacheKey(for: url, maxPixelSize: maxPixelSize)
        if let cached = previewCache.object(forKey: key) {
            return cached
        }
        if Task.isCancelled { return nil }

        if let existing = inFlightPreviews[key] {
            await existing.value
            return previewCache.object(forKey: key)
        }

        let task = Task<Void, Never> { @MainActor [weak self] in
            guard let self else { return }
            let decoded: (cgImage: CGImage, byteCost: Int)? = await self.performDecode { [self] isCancelled in
                guard !isCancelled() else { return nil }
                let result = self.decodeDownsampled(url: url, maxPixelSize: maxPixelSize, isThumbnail: false)
                guard !isCancelled() else { return nil }
                return result
            }
            self.inFlightPreviews.removeValue(forKey: key)
            guard let decoded, !Task.isCancelled else { return }
            let image = NSImage(
                cgImage: decoded.cgImage,
                size: NSSize(width: decoded.cgImage.width, height: decoded.cgImage.height)
            )
            self.previewCache.setObject(image, forKey: key, cost: decoded.byteCost)
        }
        inFlightPreviews[key] = task

        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
        return previewCache.object(forKey: key)
    }

    @MainActor
    public func fullResolution(for url: URL) async -> NSImage? {
        if let cached = cachedFullResolution(for: url) {
            return cached
        }

        if Task.isCancelled { return nil }

        let decodedCG: CGImage? = await performDecode { [self] isCancelled in
            guard !isCancelled() else { return nil }
            let cgImage = self.decodeFullResolution(url: url)
            guard !isCancelled() else { return nil }
            return cgImage
        }

        guard let decodedCG, !Task.isCancelled else { return nil }
        let image = NSImage(
            cgImage: decodedCG,
            size: NSSize(width: decodedCG.width, height: decodedCG.height)
        )
        storeFullResolution(image, for: url)
        return image
    }

    private func cachedFullResolution(for url: URL) -> NSImage? {
        fullResLock.withLock {
            guard let entry = fullResCache, entry.url == url else { return nil }
            return entry.image
        }
    }

    private func storeFullResolution(_ image: NSImage, for url: URL) {
        fullResLock.withLock {
            fullResCache = (url: url, image: image)
        }
    }

    // MARK: - Prefetch Management

    public func prefetch(urls: [URL], maxPixelSize: Int = 360, isPreview: Bool = false) {
        guard maxPixelSize > 0 else { return }

        for url in urls {
            let cacheKey = cacheKey(for: url, maxPixelSize: maxPixelSize)
            if isPreview {
                if previewCache.object(forKey: cacheKey) != nil { continue }
            } else {
                if thumbnailCache.object(forKey: cacheKey) != nil { continue }
            }

            let key = PrefetchKey(url: url, isPreview: isPreview)

            prefetchLock.lock()
            let alreadyRunning = prefetchTasks[key] != nil
            if !alreadyRunning {
                let task = Task(priority: .utility) { @MainActor [weak self] in
                    guard let self else { return }
                    if isPreview {
                        _ = await self.preview(for: url, maxPixelSize: maxPixelSize)
                    } else {
                        _ = await self.thumbnail(for: url, maxPixelSize: maxPixelSize)
                    }
                    self.removePrefetchTask(for: key)
                }
                prefetchTasks[key] = task
            }
            prefetchLock.unlock()
        }
    }

    public func cancelPrefetch(for urls: [URL]) {
        guard !urls.isEmpty else { return }
        let urlSet = Set(urls)
        var tasksToCancel: [Task<Void, Never>] = []

        prefetchLock.lock()
        for key in prefetchTasks.keys where urlSet.contains(key.url) {
            if let task = prefetchTasks.removeValue(forKey: key) {
                tasksToCancel.append(task)
            }
        }
        prefetchLock.unlock()

        for task in tasksToCancel {
            task.cancel()
        }
    }

    public func cancelAllPrefetches() {
        prefetchLock.lock()
        let tasks = Array(prefetchTasks.values)
        prefetchTasks.removeAll()
        prefetchLock.unlock()

        for task in tasks {
            task.cancel()
        }
    }

    private func removePrefetchTask(for key: PrefetchKey) {
        prefetchLock.lock()
        prefetchTasks.removeValue(forKey: key)
        prefetchLock.unlock()
    }

    // MARK: - Core Decoding

    /// Decodes a downsampled, orientation-corrected CGImage in a single ImageIO pass
    /// without caching the full source bitmap.
    private func decodeDownsampled(
        url: URL,
        maxPixelSize: Int,
        isThumbnail: Bool = false
    ) -> (cgImage: CGImage, byteCost: Int)? {
        let sourceOptions: [CFString: Any] = [
            kCGImageSourceShouldCache: false
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions as CFDictionary) else {
            return nil
        }

        var thumbnailOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceShouldCache: false
        ]
        if isThumbnail && maxPixelSize <= 640 {
            thumbnailOptions[kCGImageSourceSubsampleFactor] = 4
        }

        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions as CFDictionary) else {
            return nil
        }

        let byteCost = cgImage.bytesPerRow * cgImage.height
        return (cgImage, byteCost)
    }

    /// Decodes the full-resolution CGImage with EXIF orientation applied when dimensions are available.
    private func decodeFullResolution(url: URL) -> CGImage? {
        let sourceOptions: [CFString: Any] = [
            kCGImageSourceShouldCache: false
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions as CFDictionary) else {
            return nil
        }

        if let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
           let width = props[kCGImagePropertyPixelWidth] as? Int,
           let height = props[kCGImagePropertyPixelHeight] as? Int,
           max(width, height) > 0 {
            let maxDimension = max(width, height)
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxDimension,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceShouldCache: false
            ]
            if let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
                return cgImage
            }
        }

        let decodeOptions: [CFString: Any] = [
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceShouldCache: false
        ]
        return CGImageSourceCreateImageAtIndex(source, 0, decodeOptions as CFDictionary)
    }

    private final class CancellationFlag: @unchecked Sendable {
        private let lock = NSLock()
        private var cancelled = false
        private var resumed = false

        var isCancelled: Bool {
            lock.lock()
            defer { lock.unlock() }
            return cancelled
        }

        func cancel() {
            lock.lock()
            cancelled = true
            lock.unlock()
        }

        func tryMarkResumed() -> Bool {
            lock.lock()
            defer { lock.unlock() }
            if resumed { return false }
            resumed = true
            return true
        }
    }

    /// Bridges synchronous ImageIO decoding onto a bounded `OperationQueue` so cancelled tasks
    /// never spawn blocked GCD threads and off-screen work is dropped before execution.
    private func performDecode<T: Sendable>(_ work: @escaping @Sendable (_ isCancelled: () -> Bool) -> T?) async -> T? {
        if Task.isCancelled { return nil }

        let flag = CancellationFlag()
        let operation = BlockOperation()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                operation.addExecutionBlock {
                    let result = flag.isCancelled ? nil : work { flag.isCancelled }
                    if flag.tryMarkResumed() {
                        continuation.resume(returning: result)
                    }
                }
                // Guarantee continuation resumes even if operation is cancelled before starting.
                operation.completionBlock = {
                    if flag.tryMarkResumed() {
                        continuation.resume(returning: nil)
                    }
                }
                decodeOperationQueue.addOperation(operation)
            }
        } onCancel: {
            flag.cancel()
            operation.cancel()
        }
    }

    private func cacheKey(for url: URL, maxPixelSize: Int) -> NSString {
        "\(url.standardizedFileURL.path)#\(maxPixelSize)" as NSString
    }
}
