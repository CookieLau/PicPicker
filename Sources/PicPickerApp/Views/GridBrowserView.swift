import AppKit
import PicPickerCore
import SwiftUI

/// Adaptive thumbnail grid for fast browsing and multi-pass culling.
struct GridBrowserView: View {
    @Bindable var store: LibraryStore

    private var cellWidth: CGFloat {
        CGFloat(min(max(store.settings.thumbnailSize, 110), 320))
    }

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: cellWidth, maximum: cellWidth * 1.25), spacing: 12)]
    }

    var body: some View {
        let photos = store.filteredPhotos
        if photos.isEmpty {
            emptyStateView
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                            PhotoGridCell(
                                photo: photo,
                                isSelected: store.selectedPhotoID == photo.id,
                                cellWidth: cellWidth,
                                store: store
                            )
                            .id(photo.id)
                            .onAppear {
                                prefetchUpcomingThumbnails(from: index, in: photos)
                            }
                        }
                    }
                    .padding(14)
                }
                .background(Color(nsColor: .windowBackgroundColor))
                .onAppear {
                    guard let selectedID = store.selectedPhotoID else { return }
                    DispatchQueue.main.async {
                        proxy.scrollTo(selectedID, anchor: .center)
                    }
                }
                .onChange(of: store.selectedPhotoID) { _, newID in
                    guard let newID else { return }
                    withAnimation(.easeInOut(duration: 0.16)) {
                        proxy.scrollTo(newID)
                    }
                }
            }
        }
    }

    private var decodePixelSize: Int {
        cellWidth <= 190 ? 380 : 640
    }

    private func prefetchUpcomingThumbnails(from index: Int, in photos: [PhotoItem]) {
        let start = index + 1
        guard start < photos.count else { return }
        let end = min(photos.count - 1, index + 12)
        let urls = (start...end).map { photos[$0].url }
        store.imagePipeline.prefetch(urls: urls, maxPixelSize: decodePixelSize, isPreview: false)
    }

    private var emptyStateView: some View {
        VStack(spacing: 12) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(.secondary)

            Text(store.l10n.t("inspector.no_selection"))
                .font(.headline)
                .foregroundStyle(.secondary)

            if !store.allPhotos.isEmpty {
                Button(store.l10n.t("sidebar.reset_filters")) {
                    store.filter.reset()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

// MARK: - Grid Cell

private struct PhotoGridCell: View {
    let photo: PhotoItem
    let isSelected: Bool
    let cellWidth: CGFloat
    @Bindable var store: LibraryStore
    @Environment(\.colorScheme) private var colorScheme

    private var imageHeight: CGFloat {
        max(84, (cellWidth * 0.72).rounded())
    }

    private var assignedTags: [PhotoTag] {
        guard !photo.tagIDs.isEmpty else { return [] }
        return store.tags.filter { photo.tagIDs.contains($0.id) }
    }

    private var thumbnailCanvasBackground: Color {
        colorScheme == .dark ? Color(white: 0.14) : Color(white: 0.92)
    }

    private var decodePixelSize: Int {
        cellWidth <= 190 ? 380 : 640
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                thumbnailCanvasBackground

                AsyncPhotoImageView(
                    url: photo.url,
                    maxPixelSize: decodePixelSize,
                    isPreview: false,
                    pipeline: store.imagePipeline,
                    contentMode: .fill
                )
                .frame(height: imageHeight)
                .frame(maxWidth: .infinity)
                .clipped()

                if photo.isRejected {
                    Color.black.opacity(colorScheme == .dark ? 0.48 : 0.34)
                }

                // Top badges
                VStack {
                    HStack(alignment: .top) {
                        if let badge = photo.badgeLabel {
                            Text(badge)
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5.5)
                                .padding(.vertical, 2)
                                .background(
                                    (photo.isRAWPaired ? Color.teal : Color.orange).opacity(0.88),
                                    in: Capsule()
                                )
                                .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                        }

                        Spacer(minLength: 4)

                        if photo.isRejected {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Color(hex: "#FF453A"))
                                .background(Circle().fill(Color.black.opacity(0.55)))
                        }
                    }
                    .padding(6)

                    Spacer()
                }
            }
            .frame(height: imageHeight)

            // Bottom metadata bar
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Text(photo.fileName)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(photo.isRejected ? .secondary : .primary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer(minLength: 2)

                    if !assignedTags.isEmpty {
                        HStack(spacing: 3) {
                            ForEach(assignedTags.prefix(4)) { tag in
                                Circle()
                                    .fill(Color(hex: tag.colorHex))
                                    .frame(width: 7, height: 7)
                                    .help(tag.name)
                            }
                            if assignedTags.count > 4 {
                                Text("+\(assignedTags.count - 4)")
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                HStack(spacing: 2) {
                    if photo.rating > 0 {
                        ForEach(1...5, id: \.self) { star in
                            Image(systemName: star <= photo.rating ? "star.fill" : "star")
                                .font(.system(size: 9))
                                .foregroundStyle(
                                    star <= photo.rating
                                        ? Color(hex: "#FF9F0A")
                                        : Color.secondary.opacity(0.35)
                                )
                        }
                    } else {
                        Text(photo.formattedTotalFileSize)
                            .font(.system(size: 9.5))
                            .foregroundStyle(.tertiary)
                    }

                    Spacer(minLength: 0)
                }
                .frame(height: 12)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color(nsColor: .controlBackgroundColor))
        }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(
                    isSelected
                        ? Color.accentColor
                        : Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.12),
                    lineWidth: isSelected ? 2.5 : 1
                )
        )
        .shadow(
            color: isSelected
                ? Color.accentColor.opacity(0.28)
                : (colorScheme == .dark ? .clear : Color.black.opacity(0.06)),
            radius: isSelected ? 4 : 2,
            y: 1
        )
        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .onTapGesture(count: 2) {
            store.selectPhoto(id: photo.id)
            store.viewMode = .loupe
        }
        .onTapGesture(count: 1) {
            store.selectPhoto(id: photo.id)
        }
        .contextMenu {
            contextMenuContent
        }
    }

    @ViewBuilder
    private var contextMenuContent: some View {
        Menu(store.l10n.t("inspector.rating")) {
            ForEach(1...5, id: \.self) { star in
                Button {
                    store.toggleRating(star, for: photo.id)
                } label: {
                    HStack {
                        Text(String(repeating: "★", count: star))
                        if photo.rating == star {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
            Divider()
            Button(store.l10n.t("shortcut.global.clear_rating")) {
                store.toggleRating(0, for: photo.id)
            }
            .disabled(photo.rating == 0)
        }

        Button {
            store.toggleReject(for: photo.id)
        } label: {
            Label(
                store.l10n.t(photo.isRejected ? "inspector.unreject" : "inspector.reject"),
                systemImage: photo.isRejected ? "arrow.uturn.backward.circle" : "xmark.circle"
            )
        }

        if !store.tags.isEmpty {
            Menu(store.l10n.t("inspector.tags")) {
                ForEach(store.tags) { tag in
                    let isApplied = photo.tagIDs.contains(tag.id)
                    Button {
                        store.toggleTag(tag.id, for: photo.id)
                    } label: {
                        HStack {
                            Text(tag.name)
                            if let key = tag.shortcutKey, !key.isEmpty {
                                Text("[\(key.uppercased())]")
                            }
                            if isApplied {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }
        }

        Divider()

        Button {
            NSWorkspace.shared.activateFileViewerSelecting(photo.allURLs)
        } label: {
            Label("Reveal in Finder", systemImage: "finder")
        }
    }
}
