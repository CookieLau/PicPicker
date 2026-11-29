# Contributing to PicPicker

Thank you for your interest in contributing to **PicPicker**! Whether you're fixing a bug, improving memory efficiency, adding a feature, or refining translations, your contributions are welcome.

---

## Prerequisites

- **macOS 14.0 (Sonoma)** or later
- **Swift 6.0+** via Xcode 16+ or macOS Command Line Tools (`xcode-select --install`)
- Note: The package uses `swift-tools-version: 6.0` with Swift 5 language mode (`.swiftLanguageMode(.v5)`) for pragmatic concurrency ergonomics while keeping full Swift 6 toolchain compatibility.

Verify your environment:

```bash
swift --version
swift build
swift test
```

---

## Branching Strategy

1. Fork the repository and clone your fork locally.
2. Create a feature or fix branch off `main`:
   - `feat/<short-description>` for new features (e.g., `feat/compare-sync-zoom`)
   - `fix/<short-description>` for bug fixes (e.g., `fix/exif-orientation`)
   - `docs/<short-description>` for documentation updates
   - `refactor/<short-description>` for internal refactoring
3. Keep pull requests focused on a single logical change.

---

## Commit Message Convention

PicPicker follows [Conventional Commits](https://www.conventionalcommits.org/):

```text
<type>(<optional scope>): <concise imperative summary>
```

Allowed types:

- `feat:` — A new user-facing feature
- `fix:` — A bug fix
- `docs:` — Documentation-only changes
- `test:` — Adding or updating unit tests
- `refactor:` — Code changes that neither fix a bug nor add a feature
- `chore:` — Build scripts, CI, dependencies, or repository maintenance

Examples:

```text
feat(tagging): add custom single-key shortcut conflict detection
fix(image-pipeline): release CGImageSource promptly on memory warning
docs(manual): add 3-pass travel culling examples
test(catalog): cover corrupted sidecar fallback behavior
```

---

## Coding & Memory Guidelines

PicPicker's core promise is **low memory usage and instant responsiveness**:

- **No force-unwraps (`!`)** on untrusted inputs (file URLs, ImageIO dictionaries, JSON decoding, user shortcuts).
- **Never decode full-resolution bitmaps** for thumbnails or previews—always downsample via `CGImageSourceCreateThumbnailAtIndex` with `kCGImageSourceThumbnailMaxPixelSize` and `kCGImageSourceShouldCacheImmediately`.
- Keep core business logic in `PicPickerCore` so it remains headless and unit-testable without launching AppKit UI.
- Keep `PicPickerApp` focused on SwiftUI views, AppKit integration, and user interaction wiring.

---

## Running Tests

Run the full test suite before opening a PR:

```bash
swift test
```

To also verify the standalone release `.app` bundle builds cleanly:

```bash
./scripts/build_app.sh
```

---

## Localization Guidelines

PicPicker ships with full **English (`en`)** and **Simplified Chinese (`zh-Hans`)** support located in:

- `Sources/PicPickerCore/Resources/en.lproj/Localizable.strings`
- `Sources/PicPickerCore/Resources/zh-Hans.lproj/Localizable.strings`

When adding or modifying any user-facing string:

1. Use semantic, dot-separated keys (e.g., `toolbar.filter.rejected`, `dialog.trash.confirm`).
2. Add the key to **both** `en.lproj/Localizable.strings` and `zh-Hans.lproj/Localizable.strings`.
3. Verify string format specifiers (`%@`, `%d`) match across both locales.
4. Keep UI labels concise so toolbar and inspector layouts remain balanced in both languages.

---

## Pull Request Checklist

Before submitting your pull request, please verify:

- [ ] Code builds cleanly with `swift build` without new warnings.
- [ ] All existing and newly added tests pass with `swift test`.
- [ ] Release bundle script (`./scripts/build_app.sh`) succeeds if build/resource settings changed.
- [ ] New user-facing strings are localized in both `en` and `zh-Hans`.
- [ ] Documentation (`README.md`, `README_zh.md`, `docs/`) is updated if behavior or shortcuts changed.
- [ ] Commit messages follow Conventional Commits.
