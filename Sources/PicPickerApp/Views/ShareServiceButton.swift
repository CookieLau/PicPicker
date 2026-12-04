import AppKit
import SwiftUI

/// Presents the native macOS `NSSharingServicePicker` (AirDrop, Messages, Mail, Photos, Notes, etc.)
/// lazily on demand without eagerly materializing large URL arrays during SwiftUI body evaluation.
@MainActor
public enum NativeSharePresenter {
    public static func share(urls: [URL], relativeTo anchorView: NSView? = nil) {
        let existing = urls.filter { FileManager.default.fileExists(atPath: $0.path) }
        guard !existing.isEmpty else { return }

        let picker = NSSharingServicePicker(items: existing)

        if let anchorView, anchorView.window != nil {
            picker.show(relativeTo: anchorView.bounds, of: anchorView, preferredEdge: .minY)
            return
        }

        guard let window = NSApp.keyWindow ?? NSApp.mainWindow,
              let contentView = window.contentView else { return }

        let mouseInScreen = NSEvent.mouseLocation
        let mouseInWindow = window.convertPoint(fromScreen: mouseInScreen)
        let pointInView = contentView.convert(mouseInWindow, from: nil)
        let clampedX = min(max(pointInView.x, 16), max(16, contentView.bounds.width - 16))
        let clampedY = min(max(pointInView.y, 16), max(16, contentView.bounds.height - 16))
        let rect = NSRect(x: clampedX, y: clampedY, width: 1, height: 1)
        picker.show(relativeTo: rect, of: contentView, preferredEdge: .minY)
    }
}

/// SwiftUI button wrapper that anchors a native macOS `NSSharingServicePicker` directly to the button.
public struct NativeShareButton<Label: View>: View {
    private let itemsProvider: () -> [URL]
    private let label: () -> Label

    @State private var anchorView: NSView?

    public init(
        itemsProvider: @escaping () -> [URL],
        @ViewBuilder label: @escaping () -> Label
    ) {
        self.itemsProvider = itemsProvider
        self.label = label
    }

    public var body: some View {
        Button {
            let urls = itemsProvider()
            NativeSharePresenter.share(urls: urls, relativeTo: anchorView)
        } label: {
            label()
        }
        .background(
            ShareAnchorRepresentable { view in
                if anchorView !== view {
                    DispatchQueue.main.async {
                        anchorView = view
                    }
                }
            }
        )
    }
}

private struct ShareAnchorRepresentable: NSViewRepresentable {
    let onResolve: (NSView) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        onResolve(view)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        onResolve(nsView)
    }
}
