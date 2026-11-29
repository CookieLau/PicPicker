import AppKit
import PicPickerCore
import SwiftUI

/// Right-side scrollable inspector displaying culling controls, tags, EXIF metadata, and file info.
struct InspectorView: View {
    @Bindable var store: LibraryStore
    @State private var isHistogramExpanded: Bool = true

    var body: some View {
        Group {
            if let photo = store.selectedPhoto {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        cullingControlsCard(for: photo)
                        histogramCard
                        tagsCard(for: photo)
                        exifCard
                        fileInfoCard(for: photo)
                    }
                    .padding(12)
                }
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "sidebar.right")
                        .font(.system(size: 30, weight: .light))
                        .foregroundStyle(.secondary)
                    Text(store.l10n.t("inspector.no_selection"))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Quick Culling Controls Card

    private func cullingControlsCard(for photo: PhotoItem) -> some View {
        InspectorCard(title: store.l10n.t("inspector.rating"), icon: "star.leadinghalf.filled") {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    ForEach(1...5, id: \.self) { star in
                        Button {
                            store.toggleRating(star)
                        } label: {
                            Image(systemName: star <= photo.rating ? "star.fill" : "star")
                                .font(.system(size: 18))
                                .foregroundStyle(
                                    star <= photo.rating
                                        ? Color(hex: "#FF9F0A")
                                        : Color.secondary.opacity(0.45)
                                )
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                        .help("\(star)★")
                    }
                }

                HStack(spacing: 8) {
                    Button {
                        store.demoteRating()
                    } label: {
                        Text(store.l10n.t("inspector.demote"))
                            .font(.system(size: 11.5, weight: .medium))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(photo.rating == 0)

                    Button {
                        store.promoteRating()
                    } label: {
                        Text(store.l10n.t("inspector.promote"))
                            .font(.system(size: 11.5, weight: .medium))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(photo.rating >= 5)
                }

                if photo.isRejected {
                    Button {
                        store.toggleReject()
                    } label: {
                        Label(
                            store.l10n.t("inspector.unreject"),
                            systemImage: "arrow.uturn.backward.circle.fill"
                        )
                        .font(.system(size: 12, weight: .medium))
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color(hex: "#FF453A"))
                    .controlSize(.regular)
                } else {
                    Button {
                        store.toggleReject()
                    } label: {
                        Label(
                            store.l10n.t("inspector.reject"),
                            systemImage: "xmark.circle.fill"
                        )
                        .font(.system(size: 12, weight: .medium))
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                }
            }
        }
    }

    // MARK: - Histogram Card

    private var histogramCard: some View {
        InspectorCard(
            title: localized("inspector.histogram", en: "Histogram", zh: "直方图"),
            icon: "chart.bar.xaxis",
            trailing: {
                HStack(spacing: 6) {
                    Button {
                        store.toggleClippingWarning()
                    } label: {
                        Text("J")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(
                                store.showClippingWarning ? Color.white : Color.secondary
                            )
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 1.5)
                            .background(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(
                                        store.showClippingWarning
                                            ? Color(hex: "#FF9F0A")
                                            : Color.primary.opacity(0.08)
                                    )
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .strokeBorder(
                                        store.showClippingWarning
                                            ? Color(hex: "#FF453A").opacity(0.65)
                                            : Color.primary.opacity(0.14),
                                        lineWidth: 0.75
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                    .help(
                        localized(
                            "histogram.toggle_clipping",
                            en: "Toggle Highlight/Shadow Clipping Overlay (J)",
                            zh: "切换高光/暗部溢出警告 (J)"
                        )
                    )

                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            isHistogramExpanded.toggle()
                        }
                    } label: {
                        Image(systemName: isHistogramExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 16, height: 16)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        ) {
            if isHistogramExpanded {
                HistogramView(
                    histogram: store.currentHistogram,
                    showClippingWarning: store.showClippingWarning,
                    onToggleClipping: { store.toggleClippingWarning() },
                    l10n: store.l10n
                )
            }
        }
    }

    // MARK: - Tags Card

    private func tagsCard(for photo: PhotoItem) -> some View {
        InspectorCard(
            title: store.l10n.t("inspector.tags"),
            icon: "tag",
            trailing: {
                Button {
                    store.showTagManager = true
                } label: {
                    Image(systemName: "plus.circle")
                        .font(.system(size: 13))
                }
                .buttonStyle(.plain)
                .help(store.l10n.t("sidebar.manage_tags"))
            }
        ) {
            let grouped = TagCategory.allCases.compactMap { category -> (TagCategory, [PhotoTag])? in
                let items = store.tags.filter { $0.category == category }
                return items.isEmpty ? nil : (category, items)
            }

            if grouped.isEmpty {
                Text(store.l10n.t("tag.no_shortcut"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(grouped, id: \.0) { category, categoryTags in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(store.l10n.t(category.localizationKey))
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .textCase(.uppercase)

                            VStack(spacing: 4) {
                                ForEach(categoryTags) { tag in
                                    tagRow(tag: tag, isApplied: photo.tagIDs.contains(tag.id))
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func tagRow(tag: PhotoTag, isApplied: Bool) -> some View {
        Button {
            store.toggleTag(tag.id)
        } label: {
            HStack(spacing: 7) {
                Circle()
                    .fill(Color(hex: tag.colorHex))
                    .frame(width: 8, height: 8)

                Text(tag.name)
                    .font(.system(size: 12, weight: isApplied ? .semibold : .regular))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                if isApplied {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(Color(hex: tag.colorHex))
                }

                if let key = tag.shortcutKey, !key.isEmpty {
                    Text(key.uppercased())
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(Color.primary.opacity(0.08))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.75)
                        )
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isApplied ? Color(hex: tag.colorHex).opacity(0.16) : Color.primary.opacity(0.03))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(
                        isApplied ? Color(hex: tag.colorHex).opacity(0.45) : Color.clear,
                        lineWidth: 1
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - EXIF Metadata Card

    private var exifCard: some View {
        InspectorCard(title: store.l10n.t("inspector.exif"), icon: "camera.aperture") {
            if let exif = store.currentExif {
                let cameraText = formattedCameraName(make: exif.cameraMake, model: exif.cameraModel)
                let exposure = exif.exposureSummary
                let dateText = exif.dateTaken.map { $0.formatted(date: .abbreviated, time: .shortened) }
                let hasAny = cameraText != nil || exif.lensModel != nil || !exposure.isEmpty
                    || exif.resolutionText != nil || dateText != nil || exif.colorProfile != nil

                if hasAny {
                    VStack(alignment: .leading, spacing: 6) {
                        if let cameraText {
                            metadataRow(label: store.l10n.t("inspector.camera"), value: cameraText)
                        }
                        if let lens = exif.lensModel {
                            metadataRow(label: store.l10n.t("inspector.lens"), value: lens)
                        }
                        if !exposure.isEmpty {
                            metadataRow(label: store.l10n.t("inspector.exposure"), value: exposure)
                        }
                        if let resolution = exif.resolutionText {
                            metadataRow(label: store.l10n.t("inspector.resolution"), value: resolution)
                        }
                        if let dateText {
                            metadataRow(label: store.l10n.t("inspector.date_taken"), value: dateText)
                        }
                        if let profile = exif.colorProfile {
                            metadataRow(label: "Color Profile", value: profile)
                        }
                    }
                } else {
                    Text("—")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("—")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - File Info Card

    private func fileInfoCard(for photo: PhotoItem) -> some View {
        InspectorCard(title: store.l10n.t("inspector.file_info"), icon: "doc.text") {
            VStack(alignment: .leading, spacing: 7) {
                metadataRow(label: store.l10n.t("sort.file_name"), value: photo.fileName)
                metadataRow(label: "Path", value: photo.relativePath)

                if photo.isRAWPaired {
                    if let pairedRAWName = photo.pairedRAWURL?.lastPathComponent {
                        metadataRow(label: "Paired RAW", value: pairedRAWName)
                    }
                    metadataRow(label: store.l10n.t("inspector.file_size"), value: photo.formattedFileSize)
                    metadataRow(label: "Total Size", value: photo.formattedTotalFileSize)
                } else {
                    metadataRow(label: store.l10n.t("inspector.file_size"), value: photo.formattedFileSize)
                }

                HStack(alignment: .center) {
                    Text("Format")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    HStack(spacing: 5) {
                        Text(photo.fileExtension.uppercased())
                            .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        if let badge = photo.badgeLabel {
                            Text(badge)
                                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5.5)
                                .padding(.vertical, 1.5)
                                .background(
                                    (photo.isRAWPaired ? Color.teal : Color.orange).opacity(0.9),
                                    in: Capsule()
                                )
                        }
                    }
                }

                Divider()
                    .padding(.vertical, 2)

                Button {
                    NSWorkspace.shared.activateFileViewerSelecting(photo.allURLs)
                } label: {
                    Label("Reveal in Finder", systemImage: "finder")
                        .font(.system(size: 12, weight: .medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
    }

    // MARK: - Helpers

    private func metadataRow(label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .layoutPriority(1)

            Spacer(minLength: 4)

            Text(value)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.trailing)
                .lineLimit(2)
                .truncationMode(.middle)
                .textSelection(.enabled)
        }
    }

    private func formattedCameraName(make: String?, model: String?) -> String? {
        switch (make, model) {
        case let (make?, model?):
            if model.lowercased().hasPrefix(make.lowercased()) {
                return model
            }
            return "\(make) \(model)"
        case let (nil, model?):
            return model
        case let (make?, nil):
            return make
        case (nil, nil):
            return nil
        }
    }

    private func localized(_ key: String, en: String, zh: String) -> String {
        let translated = store.l10n.t(key)
        if translated != key {
            return translated
        }
        return store.l10n.effectiveLanguageCode == "zh-Hans" ? zh : en
    }
}

// MARK: - Inspector Card Container

private struct InspectorCard<Trailing: View, Content: View>: View {
    let title: String
    let icon: String
    let trailing: Trailing
    let content: Content
    @Environment(\.colorScheme) private var colorScheme

    init(
        title: String,
        icon: String,
        @ViewBuilder trailing: () -> Trailing = { EmptyView() },
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.icon = icon
        self.trailing = trailing()
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
                Spacer()
                trailing
            }

            content
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(
                    Color.primary.opacity(colorScheme == .dark ? 0.1 : 0.08),
                    lineWidth: 1
                )
        )
    }
}
