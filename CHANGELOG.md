# Changelog

All notable changes to **PicPicker** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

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

[Unreleased]: https://github.com/cookielau/PicPicker/compare/v0.2.0...HEAD
[0.2.0]: https://github.com/cookielau/PicPicker/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/cookielau/PicPicker/releases/tag/v0.1.0
