import AppKit
import PicPickerCore
import SwiftUI

/// Modal sheet for batch-exporting the currently filtered photos to a target directory
/// with RAW/JPEG file-mode selection, Copy/Move operation, and optional rating subfolders.
public struct ExportSheet: View {
    @Bindable public var store: LibraryStore
    @Environment(\.dismiss) private var dismiss

    @State private var destinationURL: URL?
    @State private var fileMode: ExportFileMode = .both
    @State private var operation: ExportOperation = .copy
    @State private var organizeByRating: Bool = false
    @State private var embedMetadata: Bool = true
    @State private var includeXmp: Bool = false
    @State private var isExporting: Bool = false
    @State private var exportResult: ExportResult?
    @State private var exportedDestinationURL: URL?

    public init(store: LibraryStore) {
        self.store = store
    }

    private var isChinese: Bool {
        store.l10n.effectiveLanguageCode == "zh-Hans"
    }

    private func tr(_ key: String, en: String, zh: String) -> String {
        let resolved = store.l10n.t(key)
        if resolved != key {
            return resolved
        }
        return isChinese ? zh : en
    }

    private var filteredPhotos: [PhotoItem] {
        store.filteredPhotos
    }

    private var exportPlan: (items: [(photo: PhotoItem, url: URL, fileSize: Int64)], skippedPhotos: Int) {
        ExportService.resolveFiles(for: filteredPhotos, fileMode: fileMode)
    }

    private var plannedTotalBytes: Int64 {
        exportPlan.items.reduce(into: Int64(0)) { partial, entry in
            partial += max(0, entry.fileSize)
        }
    }

    private var formattedPlannedBytes: String {
        ByteCountFormatter.string(fromByteCount: plannedTotalBytes, countStyle: .file)
    }

    private var canExport: Bool {
        !isExporting && destinationURL != nil && !exportPlan.items.isEmpty
    }

    public var body: some View {
        VStack(spacing: 0) {
            headerView
            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    summaryCard

                    if exportPlan.skippedPhotos > 0 {
                        skippedWarningBanner(count: exportPlan.skippedPhotos)
                    }

                    if let result = exportResult {
                        resultBanner(result)
                    }

                    optionsCard
                }
                .padding(18)
            }

            Divider()
            footerView
        }
        .frame(width: 540, height: 500)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Header

    private var headerView: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Color.accentColor.opacity(0.14))
                    .frame(width: 38, height: 38)
                Image(systemName: "square.and.arrow.up.fill")
                    .font(.system(size: 17))
                    .foregroundStyle(Color.accentColor)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(tr("export.title", en: "Export Filtered Picks", zh: "导出当前筛选照片"))
                    .font(.headline)
                Text(
                    tr(
                        "export.subtitle",
                        en: "Copy or move currently filtered photos to a target folder",
                        zh: "将当前筛选视图中的照片批量复制或移动到目标文件夹"
                    )
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }

    // MARK: - Live Summary Card

    private var summaryCard: some View {
        HStack(spacing: 0) {
            summaryMetric(
                title: tr("export.summary.photos", en: "Photos", zh: "照片数"),
                value: "\(filteredPhotos.count)",
                icon: "photo.stack"
            )

            Divider()
                .frame(height: 30)

            summaryMetric(
                title: tr("export.summary.files", en: "Files to Export", zh: "导出文件数"),
                value: "\(exportPlan.items.count)",
                icon: "doc.on.doc"
            )

            Divider()
                .frame(height: 30)

            summaryMetric(
                title: tr("export.summary.size", en: "Total Size", zh: "总大小"),
                value: formattedPlannedBytes,
                icon: "externaldrive"
            )
        }
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.75)
        )
    }

    private func summaryMetric(title: String, value: String, icon: String) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(value)
                .font(.system(size: 15, weight: .semibold, design: .monospaced))
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Banners

    private func skippedWarningBanner(count: Int) -> some View {
        HStack(spacing: 9) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(store.l10n.t("export.skipped_note", count))
                .font(.caption)
                .foregroundStyle(.primary)
            Spacer()
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.orange.opacity(0.12))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.28), lineWidth: 0.75)
        )
    }

    private func resultBanner(_ result: ExportResult) -> some View {
        let hasFailures = !result.failures.isEmpty
        let tint: Color = hasFailures ? .orange : .green
        let exportedSize = ByteCountFormatter.string(fromByteCount: result.totalBytes, countStyle: .file)

        let summaryText: String = hasFailures
            ? store.l10n.t("export.result_partial", result.exportedFileCount, result.failures.count)
            : store.l10n.t("export.result_success", result.exportedFileCount, exportedSize)

        return HStack(spacing: 10) {
            Image(systemName: hasFailures ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(tint)

            Text(summaryText)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)

            Spacer()

            if let dest = exportedDestinationURL {
                Button(tr("export.reveal_destination", en: "Reveal in Finder", zh: "在访达中显示")) {
                    NSWorkspace.shared.activateFileViewerSelecting([dest])
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(tint.opacity(0.14))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(tint.opacity(0.32), lineWidth: 0.75)
        )
    }

    // MARK: - Options Card

    private var optionsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Destination Folder
            VStack(alignment: .leading, spacing: 6) {
                Text(tr("export.destination", en: "Destination Folder", zh: "目标文件夹"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                HStack(spacing: 10) {
                    Image(systemName: "folder.fill")
                        .foregroundStyle(destinationURL == nil ? Color.secondary : Color.accentColor)

                    Text(destinationDisplayText)
                        .font(.callout)
                        .foregroundStyle(destinationURL == nil ? .secondary : .primary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer()

                    Button(tr("export.choose_folder", en: "Choose Folder…", zh: "选择文件夹…")) {
                        if let url = FolderPickerHelper.chooseFolder() {
                            destinationURL = url
                            exportResult = nil
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(isExporting)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(nsColor: .textBackgroundColor).opacity(0.6))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.75)
                )
            }

            // File Mode
            VStack(alignment: .leading, spacing: 6) {
                Text(tr("export.file_mode", en: "Files to Export", zh: "导出文件格式"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                Picker("", selection: $fileMode) {
                    Text(tr("export.mode.both", en: "All (RAW + JPEG)", zh: "全部（RAW + JPEG）"))
                        .tag(ExportFileMode.both)
                    Text(tr("export.mode.jpeg_only", en: "JPEG / Standard Only", zh: "仅 JPEG"))
                        .tag(ExportFileMode.jpegOnly)
                    Text(tr("export.mode.raw_only", en: "RAW Only", zh: "仅 RAW"))
                        .tag(ExportFileMode.rawOnly)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .disabled(isExporting)
            }

            // Operation
            VStack(alignment: .leading, spacing: 6) {
                Text(tr("export.operation", en: "Action", zh: "操作方式"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                Picker("", selection: $operation) {
                    Text(tr("export.op.copy", en: "Copy Files", zh: "复制文件"))
                        .tag(ExportOperation.copy)
                    Text(tr("export.op.move", en: "Move Files", zh: "移动文件"))
                        .tag(ExportOperation.move)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .disabled(isExporting)
            }

            // Organize by Star Rating
            Toggle(
                tr("export.organize_by_rating", en: "Organize into Star Rating subfolders", zh: "按星级自动创建子文件夹分类"),
                isOn: $organizeByRating
            )
            .font(.callout)
            .disabled(isExporting)

            // Embed metadata into exported images
            Toggle(
                tr(
                    "export.embed_metadata",
                    en: "Embed stars & tags into exported images (JPEG/HEIC/PNG/TIFF)",
                    zh: "将星级与标签无损嵌入导出的图片（JPEG/HEIC/PNG/TIFF）"
                ),
                isOn: $embedMetadata
            )
            .font(.callout)
            .disabled(isExporting)

            // Also write .xmp sidecars
            Toggle(
                tr(
                    "export.include_xmp",
                    en: "Also write .xmp sidecars (Lightroom / Capture One)",
                    zh: "同时生成 .xmp 附属文件（兼容 Lightroom / Capture One）"
                ),
                isOn: $includeXmp
            )
            .font(.callout)
            .disabled(isExporting)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.75)
        )
    }

    private var destinationDisplayText: String {
        guard let destinationURL else {
            return tr("export.no_destination", en: "No folder selected", zh: "尚未选择目标文件夹")
        }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let path = destinationURL.path
        if path.hasPrefix(home) {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }

    // MARK: - Footer

    private var footerView: some View {
        HStack {
            if isExporting {
                ProgressView()
                    .controlSize(.small)
                Text(tr("export.in_progress", en: "Exporting…", zh: "正在导出…"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                NativeShareButton {
                    ExportService.shareURLs(for: filteredPhotos, fileMode: fileMode)
                } label: {
                    Label(
                        tr("export.share_button", en: "Share…", zh: "直接分享…"),
                        systemImage: "square.and.arrow.up"
                    )
                }
                .buttonStyle(.bordered)
                .disabled(exportPlan.items.isEmpty)
                .help(store.l10n.t("toolbar.share"))
            }

            Spacer()

            Button(tr("export.cancel_button", en: "Cancel", zh: "取消")) {
                dismiss()
            }
            .keyboardShortcut(.cancelAction)
            .disabled(isExporting)

            Button {
                performExport()
            } label: {
                Label(
                    tr("export.confirm_button", en: "Export", zh: "开始导出"),
                    systemImage: "square.and.arrow.up"
                )
            }
            .buttonStyle(.borderedProminent)
            .disabled(!canExport)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    // MARK: - Action

    private func performExport() {
        guard let dest = destinationURL, !isExporting, !exportPlan.items.isEmpty else { return }
        isExporting = true
        exportResult = nil

        let photosSnapshot = store.filteredPhotos
        let tagsSnapshot = store.tags
        let shouldWriteXmp = includeXmp
        let useRatingSubfolders = organizeByRating

        let options = ExportOptions(
            destinationURL: dest,
            fileMode: fileMode,
            operation: operation,
            organizeByRating: organizeByRating,
            embedMetadata: embedMetadata
        )

        Task {
            let result = await store.exportFilteredPhotos(options: options)
            if shouldWriteXmp && result.exportedFileCount > 0 {
                if useRatingSubfolders {
                    let grouped = Dictionary(grouping: photosSnapshot) { photo in
                        photo.rating > 0 ? "\(photo.rating)_Stars" : "Unrated"
                    }
                    for (folderName, groupPhotos) in grouped {
                        let subfolder = dest.appendingPathComponent(folderName, isDirectory: true)
                        _ = await XmpService.exportSidecars(for: groupPhotos, tags: tagsSnapshot, in: subfolder)
                    }
                } else {
                    _ = await XmpService.exportSidecars(for: photosSnapshot, tags: tagsSnapshot, in: dest)
                }
            }
            isExporting = false
            exportResult = result
            exportedDestinationURL = dest
        }
    }
}
