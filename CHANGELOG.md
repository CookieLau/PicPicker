# Changelog

All notable changes to **PicPicker** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.3.3] - 2026-11-30

### Added

- **Lossless Embedded Stars & Tags (XMP / EXIF)**:
  - Automatically read existing in-camera / embedded star ratings in the background when opening a folder (toggleable in Settings, never overrides `.picpicker.json`).
  - Export Filtered Picks now supports losslessly embedding stars & tags directly into exported JPEG/HEIC/PNG/TIFF headers (`CGImageDestinationCopyImageSource`, zero pixel re-encoding) without touching originals.
  - Added **Library → Write Stars & Tags to Files (`⌘S`)** to embed metadata losslessly into JPEG/HEIC/PNG/TIFF and write `.xmp` sidecars for RAW files.
- **Welcome Quick Start & Action Feedback**: Added `⌘S` and `⌘E` tips to the Welcome screen and clear auto-dismissing HUD confirmation toasts for background/non-visible actions (`⌘S`, `⌘⇧X`, Clear Image Cache).

### Improved & Fixed

- **Instant Folder Opening**: Immediately enters the workspace with a scanning overlay on folder selection and hydrates embedded camera stars asynchronously in the background.
- **Grid Thumbnail Performance**: Replaced the `DispatchSemaphore` queue with a bounded `OperationQueue`, added in-flight request deduplication, synchronous zero-latency cache hits, and `4×` subsampling for crisp thumbnails.
- **HUD & Sidebar Polish**: Fixed rating HUD `%d` format specifier mismatch, prevented English Reject Status segmented picker truncation (`All / Hide / Only`), and replaced `5★ & Up` with `Exactly 5★`.

## [0.3.2] - 2026-11-30

### Changed

- **Default Tag Filter Mode**: Changed multi-tag filtering default to **Match Any (OR)** for more intuitive travel-photo category browsing.

### Fixed

- **Sidebar Filter Navigation from Loupe Mode**: Switching sidebar filters (e.g., Rejected, Rated, Unrated, Stars, or Tags) while in Loupe/Compare mode now automatically returns to Grid view, resets zoom, and reconciles the selected photo to the new filtered set.

## [0.3.1] - 2026-11-30

### Added

- **Eyesight-Centered Bottom Action Bar in Preview (Loupe) Mode**: Interactive 1–5 star rating pill, Move to Trash / Reject toggle, assigned tag pills, and live zoom percentage readout directly underneath the preview photo (above the filmstrip).
- **Smooth Mouse-Wheel & Trackpad Pinch Zoom in Preview Mode**: Scroll the mouse wheel or pinch on the trackpad over the preview stage to zoom continuously from `100%` to `600%` with drag-to-pan and automatic full-resolution upgrade above `135%`.

## [0.3.0] - 2026-11-30

### Added

- **Synchronized 100% Zoom & Pan in Compare View**
  - Press `Z` (or click **100% Zoom**) in Compare View to inspect both photos at 100% pixel resolution side by side.
  - Added **Sync Pan** toggle for locked dual-pane dragging and **Reset Pan** to recenter both frames.
- **Adobe XMP Sidecar Export & Interop**
  - Export standard `.xmp` sidecar files (`xmp:Rating`, `dc:subject` tags, reject status) for seamless Lightroom / Capture One handoff.
  - Added **Library → Export XMP Sidecars (Lightroom)…** (`⌘⇧X`) menu command.
  - Added optional **Also write .xmp sidecars** toggle inside the Export Filtered Picks sheet.
- **Lightweight RGB / Luminance Histogram & Clipping Warning**
  - Added a low-overhead RGB + Luminance histogram in the Inspector panel.
  - Press `J` to toggle highlight/shadow clipping warnings with live HUD feedback.
- **Open Recent Folders**
  - Added **File → Open Recent** submenu with clear action and a toolbar split-button for one-click switching between recent shoots.
- **Grid Zoom Gestures & Shortcuts**
  - Added `⌘ + Scroll` and trackpad Pinch-to-Zoom in Grid View to scale thumbnails smoothly.
  - Added standard `⌘,` menu shortcut to open Settings.

### Fixed

- **Search Field Focus Dismissal**: Clicking outside the search field or pressing `Esc` / `Return` immediately releases text focus so single-key culling shortcuts resume without friction.
- **Grid Scroll Restoration**: Returning from Loupe or Compare View restores the exact scroll position for the selected photo in Grid View.

## [0.2.0] - 2026-11-30

### Added

- **RAW + JPEG Smart Pairing**
  - Automatically groups matching RAW and JPEG files in the same folder into a single item (toggleable in Settings).
  - Ratings, tags, reject flags, and Trash operations apply cleanly to both paired files in sync.
  - Inspector displays paired RAW file info and combined total size.
- **Export Filtered Picks**
  - Batch copy or move currently filtered photos to any destination folder (`Export` toolbar button & menu item).
  - Format filter modes: **All (RAW + JPEG)**, **JPEG / Standard Only**, and **RAW Only**.
  - Optional automatic organization into **Star Rating subfolders** (`5-Star`, `4-Star`, etc.) with Finder reveal upon completion.
- **Appearance Themes**
  - Added **System**, **Light**, and **Dark** appearance theme options in Settings with instant switching.
- **Native macOS App Icon**
  - Added a custom native macOS Dock & bundle app icon (`assets/AppIcon.png` / `.icns`).

### Fixed

- **Quit Catalog Flush**: Synchronously flushes pending `.picpicker.json` sidecar catalog writes on app termination so recent ratings or tags are never lost.
- **Long Folder Name Titlebar Layout**: Prevented long folder names in the window titlebar from crowding or clipping toolbar buttons.

## [0.1.0] - 2026-11-29

### Added

- **Core Culling Workflow**
  - Fast folder scanning for common photo formats (JPEG, PNG, HEIC, TIFF, RAW).
  - 1–5 star rating with repeat-key-to-clear (`1`–`5`, `0`) and multi-pass minimum-rating filters (`≥1★` through `5★`).
  - Pick (`P`), Reject (`X`), and Unflag (`U`) states with one-click filter pills.
  - Safe batch deletion of Rejected photos to the macOS Trash via `FileManager.trashItem(at:resultingItemURL:)`.
- **Scene & People Tagging**
  - Structured **Scene** and **People** tag categories with tag management UI.
  - Customizable single-key shortcuts for rapid tagging during culling.
  - Multi-tag filtering with **AND / OR** match modes.
- **View Modes**
  - **Grid (`G`)**: Responsive thumbnail contact sheet with adjustable thumbnail scale and metadata badges.
  - **Loupe (`E`)**: Single-photo inspection with zoom/pan and quick preview.
  - **Compare (`C`)**: Side-by-side comparison for evaluating burst shots.
  - Collapsible **EXIF & Inspector** panel (`I`) with lazily extracted camera/lens/exposure metadata.
- **Ultra-Low Memory ImageIO Pipeline**
  - Disk-direct thumbnail and preview downsampling using `CGImageSourceCreateThumbnailAtIndex`.
  - Byte-bounded `NSCache` tiers for thumbnails and previews.
  - Concurrency-throttled asynchronous decoding to prevent memory spikes during rapid scrolling.
  - Automatic cache purging on macOS system memory pressure via `DispatchSource.makeMemoryPressureSource`.
  - Live `phys_footprint` process memory monitor in the status bar.
- **Persistence & Localization**
  - Portable, non-destructive `.picpicker.json` sidecar catalog stored inside each photo folder.
  - Bilingual English (`en`) and Simplified Chinese (`zh-Hans`) interface.
- **Distribution & Tooling**
  - Two-target SwiftPM package (`PicPickerCore` + `PicPickerApp`) with `PicPickerCoreTests`.
  - Standalone macOS `.app` packager script (`scripts/build_app.sh`).
  - GitHub Actions CI workflow for automated build, test, and bundle verification.

[Unreleased]: https://github.com/cookielau/PicPicker/compare/v0.3.0...HEAD
[0.3.0]: https://github.com/cookielau/PicPicker/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/cookielau/PicPicker/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/cookielau/PicPicker/releases/tag/v0.1.0
