# PicPicker Architecture

This document describes the module structure, memory-efficient ImageIO pipeline, sidecar persistence format, and keyboard event architecture of **PicPicker**.

---

## 1. Two-Target SwiftPM Layout

PicPicker is organized as a Swift Package (`swift-tools-version: 6.0`, macOS 14+, Swift 5 language mode) split into two production targets and one test target:

```text
Package.swift
├── PicPickerCore (Library)
│   ├── Models/        # PhotoItem, FlagStatus, Tag, TagCategory, FilterState, CatalogDocument
│   ├── State/         # Observable app/culling state, selection, filtering, multi-pass actions
│   ├── Services/      # ImageIO loader & cache, EXIF reader, Sidecar store, Trash service, Memory monitor
│   ├── Localization/  # Bundle.module localization helpers (en / zh-Hans)
│   └── Resources/     # en.lproj & zh-Hans.lproj Localizable.strings
├── PicPickerApp (Executable: "PicPicker")
│   └── Views/         # SwiftUI Grid/Loupe/Compare views, Inspector, Tag Manager, AppKit event monitor
└── PicPickerCoreTests (Test Target)
    └── *Tests.swift   # Fast, headless unit tests against PicPickerCore
```

### Why Two Targets?

1. **Headless Testability**: All domain rules (repeat-to-clear star ratings, multi-tag AND/OR filtering, custom shortcut binding, sidecar JSON serialization, safe trash orchestration, and image downsampling) live in `PicPickerCore` and run via `swift test` without launching an AppKit window.
2. **Strict Separation of Concerns**: `PicPickerApp` is a thin presentation shell responsible for SwiftUI layout, AppKit keyboard/window integration, and invoking actions on `PicPickerCore`.
3. **Clean Resource Bundling**: Localized strings in `Sources/PicPickerCore/Resources` compile into `PicPicker_PicPickerCore.bundle`, which `scripts/build_app.sh` copies into `PicPicker.app/Contents/Resources/` for standalone distribution.

---

## 2. Ultra-Low Memory ImageIO Pipeline

Photo culling apps routinely suffer from multi-gigabyte memory bloat because loading a single 45MP image into an uncompressed 8-bit RGBA `NSImage` consumes ~180 MB of RAM. Scrolling past 20 photos can easily push a naive app past 3 GB.

PicPicker avoids full-resolution bitmap decoding through six coordinated mechanisms:

```text
Disk File (JPEG / HEIC / RAW / PNG)
   │
   ▼
Concurrency Semaphore (limits parallel decode workers)
   │
   ▼
CGImageSourceCreateWithURL (kCGImageSourceShouldCache: false)
   │
   ├──► Thumbnail Tier (~320–512 px) ──► Bounded NSCache (Thumbnail Budget)
   ├──► Preview Tier   (~1600–2400 px) ─► Bounded NSCache (Preview Budget)
   └──► EXIF Metadata  (Header only)  ──► Lazy on-demand dictionary (no pixel decode)
                                               ▲
DispatchSource.makeMemoryPressureSource ───────┘ (evicts caches on .warning / .critical)
```

### 2.1 Direct-from-Disk Downsampling (`CGImageSourceCreateThumbnailAtIndex`)

Instead of decoding a full image and resizing it afterward, PicPicker uses CoreGraphics/ImageIO subsampled decoding:

- `kCGImageSourceShouldCache: false` on the `CGImageSource` prevents ImageIO from retaining the full decoded image buffer.
- `kCGImageSourceCreateThumbnailFromImageAlways: true` ensures a downsampled bitmap is generated even when a file lacks an embedded thumbnail.
- `kCGImageSourceCreateThumbnailWithTransform: true` applies EXIF orientation during decode so portrait shots render upright without an extra rotation pass.
- `kCGImageSourceThumbnailMaxPixelSize` caps the longest edge to the exact display tier (grid thumbnail vs. loupe/compare preview).
- `kCGImageSourceShouldCacheImmediately: true` forces decoding on the background worker thread rather than stalling the main thread during Core Animation compositing.

### 2.2 Byte-Bounded `NSCache`

Thumbnails and larger previews are stored in separate `NSCache` instances configured with explicit `totalCostLimit` byte budgets. Each cached `CGImage` / `NSImage` reports its exact decoded bitmap byte cost:

$$\text{cost (bytes)} = \text{pixelWidth} \times \text{pixelHeight} \times 4$$

When the cache approaches its byte budget, `NSCache` automatically evicts least-recently-used entries before physical memory grows unbounded.

### 2.3 Concurrency Semaphore

Rapidly scrolling a 2,000-photo folder can enqueue dozens of decode requests simultaneously. A concurrency limiter caps the number of in-flight ImageIO decode operations (tuned to available CPU cores / memory headroom), and off-screen cells cancel pending tasks so CPU and RAM are never wasted on thumbnails that have already scrolled out of view.

### 2.4 System Memory Pressure Purging (`DispatchSource`)

PicPicker registers a `DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: ...)`. Whenever macOS signals memory pressure, PicPicker immediately calls `removeAllObjects()` on its thumbnail and preview caches so the app remains a good citizen on 8 GB and 16 GB Macs.

### 2.5 Lazy EXIF Extraction

Camera make/model, lens, focal length, aperture, shutter speed, ISO, and capture timestamp are read on demand via `CGImageSourceCopyPropertiesAtIndex` only for the currently inspected photo (when the Inspector panel is visible). Reading container headers requires only a few kilobytes and triggers zero pixel decoding.

### 2.6 Live `phys_footprint` Monitor

To make memory efficiency transparent and verifiable during real culling sessions, PicPicker polls the process's actual physical memory footprint via Mach `task_info` using `TASK_VM_INFO` (`task_vm_info_data_t.phys_footprint`)—the exact same metric reported by macOS Activity Monitor—and displays it live in the status bar.

---

## 3. Sidecar `.picpicker.json` Catalog Format

PicPicker never modifies original image files and does not require importing photos into a centralized database. Instead, each opened folder stores its culling metadata in a hidden sidecar file at `<folder>/.picpicker.json`.

### Design Goals

- **Portable**: Moving or backing up the photo folder automatically carries along all ratings, flags, and tags.
- **Human-Readable & Diffable**: Pretty-printed JSON with sorted keys and ISO-8601 timestamps.
- **Atomic Writes**: Updates are written atomically (`Data.write(to:options:.atomic)`) and debounced so rapid keystrokes never corrupt the catalog or thrash disk I/O.
- **Graceful Degradation**: Photos referenced in `.picpicker.json` that no longer exist on disk are safely ignored; newly added files in the folder appear with default unrated/unflagged metadata.

### Conceptual Schema

```json
{
  "version": 1,
  "tags": [
    {
      "id": "uuid-string",
      "name": "Landscape",
      "category": "scene",
      "shortcutKey": "a"
    },
    {
      "id": "uuid-string",
      "name": "Alice",
      "category": "people",
      "shortcutKey": "s"
    }
  ],
  "photos": {
    "IMG_0042.JPG": {
      "rating": 3,
      "flag": "picked",
      "tagIDs": ["uuid-string"]
    },
    "IMG_0043.JPG": {
      "rating": 0,
      "flag": "rejected",
      "tagIDs": []
    }
  }
}
```

Photos are keyed by filename relative to the folder root so moving the entire folder to another directory or external drive preserves every entry intact.

---

## 4. Keyboard Event Pipeline

High-speed culling depends on zero-latency single-key shortcuts (`1`–`5`, `X`, `P`, `U`, `G`, `E`, `C`, arrow keys, and custom tag keys) that work reliably regardless of which SwiftUI subview currently holds focus.

### Why AppKit `NSEvent` Monitoring?

SwiftUI's built-in `.onKeyPress` and menu `.keyboardShortcut` APIs have limitations for dynamic, user-configurable single-key shortcuts and can lose focus when switching between Grid, Loupe, and Compare views.

PicPicker routes keyboard input through a centralized AppKit local event monitor:

```text
Key Press
   │
   ▼
NSEvent.addLocalMonitorForEvents(matching: .keyDown)
   │
   ├──► Is an NSTextView / TextField active first responder?
   │       YES ──► Pass event through unmodified (allow typing in Tag Manager / Search)
   │       NO  ──▼
   ├──► Are unexpected modifiers (⌃ / ⌥ / ⌘) held?
   │       YES ──► Pass through to macOS menu bar / system shortcuts
   │       NO  ──▼
   ├──► Built-in Culling Shortcuts (←/→/↑/↓, 0–5, P/X/U, G/E/C, Z/Space, I)
   │       MATCH ──► Dispatch to PicPickerCore state & consume event (return nil)
   │       NO    ──▼
   └──► User-Defined Tag Shortcuts (dynamic lookup in Tag registry)
           MATCH ──► Toggle tag on current selection & consume event (return nil)
           NO    ──► Pass event through
```

### Key Safeguards

- **Text Input Safety**: Whenever a text field (e.g., creating a new tag or editing a tag name) is the window's `firstResponder`, the monitor yields immediately so single-key culling shortcuts never hijack typing.
- **Repeat-to-Clear Rating**: Pressing the photo's current star rating key (e.g., pressing `3` on a `3★` photo) clears the rating to `0`, matching intuitive rapid-culling muscle memory.
- **Reserved Key Protection**: Built-in navigation, view, rating, and flag keys are reserved so custom tag shortcuts cannot accidentally shadow core culling actions.
