import AppKit
import PicPickerCore
import SwiftUI

public extension Color {
    /// Initializes a `Color` from a hex string in `#RRGGBB`, `RRGGBB`, `#RRGGBBAA`, or `RRGGBBAA` format.
    /// Falls back to a neutral accent color if the string cannot be parsed.
    init(hex: String) {
        let cleaned = hex
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")

        var value: UInt64 = 0
        guard Scanner(string: cleaned).scanHexInt64(&value) else {
            self = Color(red: 0.04, green: 0.52, blue: 1.0)
            return
        }

        switch cleaned.count {
        case 6:
            let r = Double((value >> 16) & 0xFF) / 255.0
            let g = Double((value >> 8) & 0xFF) / 255.0
            let b = Double(value & 0xFF) / 255.0
            self = Color(red: r, green: g, blue: b)
        case 8:
            let r = Double((value >> 24) & 0xFF) / 255.0
            let g = Double((value >> 16) & 0xFF) / 255.0
            let b = Double((value >> 8) & 0xFF) / 255.0
            let a = Double(value & 0xFF) / 255.0
            self = Color(red: r, green: g, blue: b, opacity: a)
        default:
            self = Color(red: 0.04, green: 0.52, blue: 1.0)
        }
    }
}

/// Memory-conscious asynchronous photo view backed by `ImagePipeline`.
///
/// Decodes downsampled thumbnails/previews off the main thread and releases its
/// local `NSImage` reference when scrolled off-screen to keep memory minimal.
public struct AsyncPhotoImageView: View {
    public let url: URL
    public let maxPixelSize: Int
    public let isPreview: Bool
    public let pipeline: ImagePipeline
    public let contentMode: ContentMode

    @State private var image: NSImage?

    public init(
        url: URL,
        maxPixelSize: Int,
        isPreview: Bool = false,
        pipeline: ImagePipeline = .shared,
        contentMode: ContentMode = .fill
    ) {
        self.url = url
        self.maxPixelSize = maxPixelSize
        self.isPreview = isPreview
        self.pipeline = pipeline
        self.contentMode = contentMode
    }

    private var taskID: String {
        "\(url.path)-\(maxPixelSize)-\(isPreview)"
    }

    public var body: some View {
        let displayImage = image ?? pipeline.cachedImage(for: url, maxPixelSize: maxPixelSize, isPreview: isPreview)
        ZStack {
            if let displayImage {
                Image(nsImage: displayImage)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                Rectangle()
                    .fill(Color.primary.opacity(0.05))
                    .overlay {
                        Image(systemName: "photo")
                            .font(.system(size: 18, weight: .light))
                            .foregroundStyle(.secondary.opacity(0.35))
                    }
            }
        }
        .task(id: taskID) {
            if let cached = pipeline.cachedImage(for: url, maxPixelSize: maxPixelSize, isPreview: isPreview) {
                image = cached
                return
            }
            let loaded: NSImage?
            if isPreview {
                loaded = await pipeline.preview(for: url, maxPixelSize: maxPixelSize)
            } else {
                loaded = await pipeline.thumbnail(for: url, maxPixelSize: maxPixelSize)
            }
            guard !Task.isCancelled else { return }
            image = loaded
        }
        .onDisappear {
            image = nil
        }
    }
}

/// Helper for presenting a native macOS folder selection panel.
@MainActor
public struct FolderPickerHelper {
    public static func chooseFolder() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.resolvesAliases = true

        guard panel.runModal() == .OK else {
            return nil
        }
        return panel.url
    }
}
