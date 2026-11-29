<p align="center">
  <img src="assets/AppIcon.png" width="96" height="96" alt="PicPicker App Icon" />
</p>

<h1 align="center">PicPicker</h1>

<p align="center">
  <strong>Fast, lightweight Lightroom-style photo culling for macOS — without the bloat.</strong>
</p>

<p align="center">
  <a href="https://www.apple.com/macos/"><img src="https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white" alt="macOS 14+" /></a>
  <a href="https://swift.org/"><img src="https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white" alt="Swift 6" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue.svg" alt="License: MIT" /></a>
</p>

<p align="center">
  English | <a href="README_zh.md">简体中文</a>
</p>

---

## Why PicPicker?

After a trip or a shoot, you often return with hundreds or thousands of photos. Opening a heavy catalog-based editor just to weed out blurry shots, compare near-duplicates, and pick your best frames feels slow and overkill.

**PicPicker** is a native macOS app built with SwiftUI, AppKit, and ImageIO, designed specifically for **high-speed, keyboard-driven photo culling** with minimal memory footprint. Point it at any folder, fly through your shots in multiple passes, tag scenes and people with single keystrokes, and safely send rejects to the macOS Trash.

---

## Features

- **Batch Reject & Safe Trash** — Mark rejects with `X`, review them with one-click filtering, and batch-move them to the macOS Trash (recoverable, never permanent `rm`).
- **1–5 Star Rating & Multi-Pass Promotion** — Rate photos with `1`–`5` (press the same key again or `0` to clear). Filter by `≥1★`, `≥3★`, etc. to narrow down keepers across multiple culling passes.
- **Scene & People Tags with Custom Shortcuts** — Categorize photos into **Scene** and **People** tags, assign custom single-key shortcuts for instant tagging, and filter with multi-tag **AND / OR** logic.
- **Grid, Loupe & Compare Views** — Seamlessly switch between Contact Sheet **Grid (`G`)**, full-frame **Loupe (`E`)** with zoom/pan, and side-by-side **Compare (`C`)** for picking the sharpest frame from bursts.
- **Ultra-Low Memory ImageIO Pipeline** — Uses `CGImageSourceCreateThumbnailAtIndex` downsampling directly from disk without decoding full 40MP+ bitmaps, backed by byte-bounded `NSCache`, concurrency throttling, automatic `DispatchSource` memory-pressure purging, lazy EXIF extraction, and a live `phys_footprint` memory monitor.
- **Non-Destructive Sidecar Catalog** — All ratings, flags, tags, and custom shortcuts are stored in a portable `.picpicker.json` sidecar file inside the folder—no monolithic database, no photo file modification.
- **RAW + JPEG Smart Pairing** — Automatically groups matching RAW and JPEG files in the same folder into a single item so ratings, tags, and Trash operations stay synchronized across both files.
- **Export Filtered Picks** — Batch copy or move currently filtered photos to a target folder, choose **All (RAW + JPEG)**, **JPEG / Standard Only**, or **RAW Only**, and optionally organize outputs into star-rating subfolders.
- **Light, Dark & System Themes** — Switch seamlessly between **System**, **Light**, and **Dark** appearances in Settings.
- **Bilingual UI (English / 简体中文)** — Full localization with instant language switching.

---

## Quick Start

### Prerequisites

- **macOS 14.0 (Sonoma)** or later
- **Swift 6.0+** (Xcode 16+ or macOS Command Line Tools)

### Run from Source

```bash
git clone https://github.com/cookielau/PicPicker.git
cd PicPicker
swift run
```

### Build a Standalone `.app` Bundle

```bash
./scripts/build_app.sh
open dist/PicPicker.app
```

To install system-wide, copy `dist/PicPicker.app` into `/Applications/`.

### Run Unit Tests

```bash
swift test
```

---

## Keyboard Shortcuts

| Category | Shortcut | Action |
| :--- | :--- | :--- |
| **Navigation** | `←` / `→` / `↑` / `↓` | Move selection |
| **View Modes** | `G` | Grid view |
| | `E` | Loupe (single-photo) view |
| | `C` | Side-by-side Compare view |
| **Rating** | `1` – `5` | Set 1–5 star rating (press again to clear) |
| | `0` | Clear star rating |
| **Flagging** | `P` | Mark as Picked |
| | `X` | Mark as Rejected |
| | `U` | Unflag (reset flag) |
| **Tagging** | Custom single keys (e.g. `A`, `S`, `D`, ...) | Toggle assigned Scene / People tag |
| **Loupe / Zoom** | `Z` / `Space` | Toggle 100% zoom / quick preview |
| **Utility** | `I` | Toggle EXIF & Inspector panel |
| | `⌘O` | Open photo folder |
| | `⌘⌫` | Move all Rejected photos to macOS Trash |

> See the [User Manual](docs/USER_MANUAL.md) for the recommended 3-pass culling workflow and custom shortcut configuration.

---

## Architecture

PicPicker is structured as a clean two-target Swift Package:

```text
PicPicker
├── Sources/
│   ├── PicPickerCore/        # Pure models, state, ImageIO pipeline, sidecar persistence, localization
│   └── PicPickerApp/         # SwiftUI views, AppKit keyboard monitor, macOS window chrome
├── Tests/
│   └── PicPickerCoreTests/   # Unit tests for models, filtering, tagging, catalog persistence & memory
├── scripts/
│   └── build_app.sh          # Release .app bundle packager
└── docs/
    ├── ARCHITECTURE.md       # Deep dive into ImageIO memory pipeline, sidecar format & event routing
    └── USER_MANUAL.md        # Step-by-step culling guide & shortcut customization
```

Read [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for technical details on the ImageIO downsampling pipeline, memory pressure handling, and `.picpicker.json` sidecar schema.

---

## Contributing

Contributions are welcome! Please read [CONTRIBUTING.md](CONTRIBUTING.md) for development setup, commit conventions, testing guidelines, and localization instructions.

---

## License

Released under the [MIT License](LICENSE). Copyright (c) 2026 CookieLau & PicPicker Contributors.
