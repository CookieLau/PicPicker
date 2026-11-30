@preconcurrency import AppKit
import PicPickerCore

/// Local keyboard event engine for rapid single-key photo culling shortcuts.
///
/// Installs an AppKit local `keyDown` monitor so navigation, rating, rejection,
/// view-mode switching, and custom tag shortcuts work reliably without requiring
/// SwiftUI focus tricks, while deferring cleanly to text inputs, modal sheets,
/// and standard menu command modifiers.
@MainActor
public final class KeyEventHandler {
    private var monitor: Any?
    private weak var store: LibraryStore?

    public init() {}

    public func install(store: LibraryStore) {
        uninstall()
        self.store = store
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .scrollWheel, .magnify, .leftMouseDown]) { [weak self] event in
            nonisolated(unsafe) let unsafeEvent = event
            let shouldConsume = MainActor.assumeIsolated {
                self?.handle(unsafeEvent) == nil
            }
            return shouldConsume ? nil : event
        }
    }

    public func uninstall() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        store = nil
    }

    private func handle(_ event: NSEvent) -> NSEvent? {
        guard let store else { return event }

        // Ignore shortcuts and zoom gestures while any modal sheet is presented.
        if store.showTagManager || store.showDeleteRejectedSheet || store.showExportSheet || store.showHelpManual || store.showSettings {
            return event
        }

        // Scroll Wheel:
        // - In Grid View + Cmd: adjust gallery thumbnail size smoothly.
        // - In Loupe (Preview) View: scroll wheel zooms the photo in/out smoothly (keeping bottom filmstrip scrollable).
        if event.type == .scrollWheel {
            guard store.currentFolderURL != nil else { return event }

            if store.viewMode == .grid,
               event.modifierFlags.intersection(.deviceIndependentFlagsMask).contains(.command) {
                let rawDelta = Double(event.scrollingDeltaY)
                guard rawDelta != 0 else { return nil }
                let scaledDelta = event.hasPreciseScrollingDeltas ? rawDelta * 1.4 : rawDelta * 14.0
                store.adjustThumbnailSize(by: scaledDelta)
                return nil
            }

            if store.viewMode == .loupe {
                let hasCommand = event.modifierFlags.intersection(.deviceIndependentFlagsMask).contains(.command)
                let overStage = event.locationInWindow.y > 140
                let isVerticalScroll = abs(event.scrollingDeltaY) >= abs(event.scrollingDeltaX)
                if hasCommand || (overStage && isVerticalScroll) {
                    let rawDelta = Double(event.scrollingDeltaY)
                    guard rawDelta != 0 else { return nil }
                    let zoomDelta = event.hasPreciseScrollingDeltas ? rawDelta * 0.015 : rawDelta * 0.16
                    store.adjustLoupeZoom(by: zoomDelta)
                    return nil
                }
            }

            return event
        }

        // Trackpad Pinch-to-Zoom in Grid View (thumbnail size) or Loupe View (photo zoom).
        if event.type == .magnify {
            guard store.currentFolderURL != nil else { return event }
            if store.viewMode == .grid {
                let delta = Double(event.magnification) * 180.0
                if delta != 0 {
                    store.adjustThumbnailSize(by: delta)
                }
                return nil
            } else if store.viewMode == .loupe {
                let zoomDelta = Double(event.magnification) * 2.5
                if zoomDelta != 0 {
                    store.adjustLoupeZoom(by: zoomDelta)
                }
                return nil
            }
            return event
        }

        // Clicking anywhere outside an active text field (e.g. clicking a photo) releases search focus
        // so single-key culling shortcuts work immediately.
        if event.type == .leftMouseDown {
            if let window = event.window ?? NSApp.keyWindow,
               let responderView = window.firstResponder as? NSView,
               (responderView is NSTextView || responderView is NSTextField) {
                let textContainer: NSView = (responderView as? NSTextView)?.delegate as? NSView ?? responderView
                let clickPoint = textContainer.convert(event.locationInWindow, from: nil)
                if !textContainer.bounds.contains(clickPoint) {
                    window.makeFirstResponder(nil)
                }
            }
            return event
        }

        // Ignore keyboard shortcuts while the user is typing in a text field or text editor,
        // except Esc / Return which dismiss search focus so shortcuts resume immediately.
        if let window = NSApp.keyWindow,
           let firstResponder = window.firstResponder,
           firstResponder is NSTextView || firstResponder is NSTextField {
            if event.keyCode == 53 || event.keyCode == 36 || event.keyCode == 76 {
                window.makeFirstResponder(nil)
                return nil
            }
            return event
        }

        // Ignore shortcuts when Command, Control, or Option modifiers are held
        // (Cmd+Z, Cmd+O, Cmd+T, Cmd+/, etc. are handled by SwiftUI menu commands).
        let disallowedModifiers: NSEvent.ModifierFlags = [.command, .control, .option]
        if !event.modifierFlags.intersection(disallowedModifiers).isEmpty {
            return event
        }

        let rawChars = event.characters ?? ""
        let lowerChars = (event.charactersIgnoringModifiers ?? rawChars).lowercased()

        // Allow "?" to toggle Help Manual even on the Welcome screen.
        if rawChars == "?" {
            store.showHelpManual.toggle()
            return nil
        }

        // Remaining culling shortcuts apply when a folder is loaded.
        guard store.currentFolderURL != nil else {
            return event
        }

        // Key-code based navigation and control keys.
        switch event.keyCode {
        case 51: // Backspace / Delete
            store.toggleReject()
            return nil
        case 36, 76: // Return / Numpad Enter
            store.viewMode = (store.viewMode == .grid) ? .loupe : .grid
            return nil
        case 53: // Escape
            if store.isLoupeZoomed || store.loupeZoomScale > 1.01 {
                store.resetLoupeZoom()
                return nil
            } else if store.viewMode != .grid {
                store.viewMode = .grid
                return nil
            }
            return event
        case 123, 126: // Left / Up Arrow
            store.selectPrevious()
            return nil
        case 124, 125: // Right / Down Arrow
            store.selectNext()
            return nil
        default:
            break
        }

        // Character-based culling shortcuts.
        if rawChars == "+" || rawChars == "=" || lowerChars == "]" {
            store.promoteRating()
            return nil
        }
        if rawChars == "-" || lowerChars == "[" {
            store.demoteRating()
            return nil
        }

        switch lowerChars {
        case "1", "2", "3", "4", "5":
            if let digit = Int(lowerChars) {
                store.toggleRating(digit)
                return nil
            }
        case "0":
            store.toggleRating(0)
            return nil
        case "x":
            store.toggleReject()
            return nil
        case "g":
            store.viewMode = .grid
            return nil
        case "e":
            store.viewMode = .loupe
            return nil
        case "c":
            store.enterCompareMode()
            return nil
        case "z":
            if store.viewMode == .loupe {
                if store.isLoupeZoomed || store.loupeZoomScale > 1.01 {
                    store.resetLoupeZoom()
                } else {
                    store.isLoupeZoomed = true
                }
            } else if store.viewMode == .compare {
                store.isLoupeZoomed.toggle()
            }
            return nil
        case "j":
            store.toggleClippingWarning()
            return nil
        case " ":
            store.viewMode = (store.viewMode == .grid) ? .loupe : .grid
            return nil
        default:
            break
        }

        // Single-letter custom tag shortcuts.
        if lowerChars.count == 1, let scalar = lowerChars.unicodeScalars.first,
           CharacterSet.letters.contains(scalar) {
            if store.handleCustomTagShortcut(lowerChars) {
                return nil
            }
        }

        return event
    }
}
