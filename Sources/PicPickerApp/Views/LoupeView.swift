import AppKit
import PicPickerCore
import SwiftUI

/// High-resolution single-photo inspection view with 1:1 pan zoom and memory-efficient filmstrip.
struct LoupeView: View {
    @Bindable var store: LibraryStore
    @Environment(\.colorScheme) private var colorScheme

    @State private var fullResImage: NSImage?
    @State private var isLoadingFullRes: Bool = false
    @State private var clippingOverlayImage: NSImage?
    @State private var panOffset: CGSize = .zero
    @State private var dragBaseOffset: CGSize = .zero
    @State private var isHoveringStage: Bool = false

    private var stageBackground: Color {
        colorScheme == .dark ? Color(white: 0.08) : Color(white: 0.93)
    }

    var body: some View {
        VStack(spacing: 0) {
            if let photo = store.selectedPhoto {
                topInfoBar(for: photo)
                Divider()
                mainStage(for: photo)
                Divider()
                bottomActionBar(for: photo)
                Divider()
                filmstripBar
            } else {
                emptyState
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onChange(of: store.selectedPhotoID) { _, _ in
            resetZoomState()
            clippingOverlayImage = nil
        }
        .onChange(of: store.isLoupeZoomed) { _, zoomed in
            if !zoomed && store.loupeZoomScale <= 1.01 {
                resetZoomState()
            }
        }
        .onChange(of: store.loupeZoomScale) { _, scale in
            if scale <= 1.01 && !store.isLoupeZoomed {
                panOffset = .zero
                dragBaseOffset = .zero
                fullResImage = nil
                isLoadingFullRes = false
            }
        }
        .onChange(of: store.showClippingWarning) { _, active in
            if !active {
                clippingOverlayImage = nil
            }
        }
        .onDisappear {
            resetZoomState()
            clippingOverlayImage = nil
        }
    }

    // MARK: - Top Info Bar

    private func topInfoBar(for photo: PhotoItem) -> some View {
        let list = store.filteredPhotos
        let indexText: String = {
            guard let idx = store.selectedFilteredIndex else { return "— / \(list.count)" }
            return "\(idx + 1) / \(list.count)"
        }()

        return HStack(spacing: 12) {
            HStack(spacing: 6) {
                Text(photo.fileName)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)

                if let badge = photo.badgeLabel {
                    Text(badge)
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            (photo.isRAWPaired ? Color.teal : Color.orange).opacity(0.88),
                            in: Capsule()
                        )
                }

                Text(indexText)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
            }

            Spacer(minLength: 8)

            // Interactive 5-star rating bar
            HStack(spacing: 3) {
                ForEach(1...5, id: \.self) { star in
                    Button {
                        store.toggleRating(star)
                    } label: {
                        Image(systemName: star <= photo.rating ? "star.fill" : "star")
                            .font(.system(size: 13))
                            .foregroundStyle(
                                star <= photo.rating
                                    ? Color(hex: "#FF9F0A")
                                    : Color.secondary.opacity(0.5)
                            )
                    }
                    .buttonStyle(.plain)
                    .help("\(star)★")
                }
            }

            // Demote / Promote buttons ([ / ])
            HStack(spacing: 4) {
                Button {
                    store.demoteRating()
                } label: {
                    Image(systemName: "minus.circle")
                        .font(.system(size: 13))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(photo.rating == 0)
                .help("\(store.l10n.t("inspector.demote")) ([)")

                Button {
                    store.promoteRating()
                } label: {
                    Image(systemName: "plus.circle")
                        .font(.system(size: 13))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(photo.rating >= 5)
                .help("\(store.l10n.t("inspector.promote")) (])")
            }

            // Reject toggle (X)
            Button {
                store.toggleReject()
            } label: {
                Label(
                    store.l10n.t(photo.isRejected ? "inspector.unreject" : "inspector.reject"),
                    systemImage: photo.isRejected ? "xmark.circle.fill" : "xmark.circle"
                )
                .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.bordered)
            .tint(photo.isRejected ? Color(hex: "#FF453A") : nil)
            .controlSize(.small)
            .help("\(store.l10n.t("shortcut.global.reject")) (X)")

            // Clipping warning toggle (J)
            if store.showClippingWarning {
                Button {
                    store.toggleClippingWarning()
                } label: {
                    Label("J", systemImage: "sun.max.trianglebadge.exclamationmark")
                        .font(.system(size: 12, weight: .semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(hex: "#FF9F0A"))
                .controlSize(.small)
                .help(
                    localized(
                        "histogram.toggle_clipping",
                        en: "Highlight/Shadow Clipping Overlay (J)",
                        zh: "高光/暗部溢出警告 (J)"
                    )
                )
            } else {
                Button {
                    store.toggleClippingWarning()
                } label: {
                    Label("J", systemImage: "sun.max.trianglebadge.exclamationmark")
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help(
                    localized(
                        "histogram.toggle_clipping",
                        en: "Highlight/Shadow Clipping Overlay (J)",
                        zh: "高光/暗部溢出警告 (J)"
                    )
                )
            }

            // Zoom 100% toggle (Z)
            if store.isLoupeZoomed {
                Button {
                    store.isLoupeZoomed.toggle()
                } label: {
                    Label("100%", systemImage: "minus.magnifyingglass")
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.accentColor)
                .controlSize(.small)
                .help("\(store.l10n.t("shortcut.global.zoom")) (Z)")
            } else {
                Button {
                    store.isLoupeZoomed.toggle()
                } label: {
                    Label("100%", systemImage: "plus.magnifyingglass")
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("\(store.l10n.t("shortcut.global.zoom")) (Z)")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.bar)
    }

    // MARK: - Main Stage

    private func mainStage(for photo: PhotoItem) -> some View {
        let list = store.filteredPhotos
        let currentIdx = store.selectedFilteredIndex ?? 0
        let canGoPrevious = currentIdx > 0
        let canGoNext = currentIdx < list.count - 1

        return ZStack {
            stageBackground

            if store.isLoupeZoomed {
                zoomedCanvas(for: photo)
            } else {
                let scale = store.loupeZoomScale
                let isScaled = scale > 1.01

                ZStack {
                    if isScaled, let hiRes = fullResImage {
                        Image(nsImage: hiRes)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                    } else {
                        AsyncPhotoImageView(
                            url: photo.url,
                            maxPixelSize: 2400,
                            isPreview: true,
                            pipeline: store.imagePipeline,
                            contentMode: .fit
                        )
                    }

                    if store.showClippingWarning, let overlay = clippingOverlayImage {
                        Image(nsImage: overlay)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .allowsHitTesting(false)
                    }
                }
                .scaleEffect(scale)
                .offset(isScaled ? panOffset : .zero)
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture()
                        .onChanged { value in
                            guard store.loupeZoomScale > 1.01 else { return }
                            panOffset = CGSize(
                                width: dragBaseOffset.width + value.translation.width,
                                height: dragBaseOffset.height + value.translation.height
                            )
                        }
                        .onEnded { _ in
                            guard store.loupeZoomScale > 1.01 else { return }
                            dragBaseOffset = panOffset
                        }
                )
                .onTapGesture(count: 2) {
                    if store.loupeZoomScale > 1.01 {
                        store.resetLoupeZoom()
                    } else {
                        store.isLoupeZoomed = true
                    }
                }
                .task(id: "\(photo.url.path)-\(store.loupeZoomScale >= 1.35)") {
                    guard store.loupeZoomScale >= 1.35 else { return }
                    if fullResImage == nil {
                        let decoded = await store.imagePipeline.fullResolution(for: photo.url)
                        guard !Task.isCancelled else { return }
                        fullResImage = decoded
                    }
                }
                .task(id: "\(photo.url.path)-\(store.showClippingWarning)") {
                    guard store.showClippingWarning else {
                        clippingOverlayImage = nil
                        return
                    }
                    clippingOverlayImage = nil
                    let overlay = await HistogramAnalyzer.clippingOverlay(
                        for: photo.url,
                        maxPixelSize: 1200
                    )
                    guard !Task.isCancelled else { return }
                    clippingOverlayImage = overlay
                }
            }

            // Rejected status badge overlay
            if photo.isRejected {
                VStack {
                    HStack {
                        Spacer()
                        Label(store.l10n.t("sidebar.rejected"), systemImage: "xmark.circle.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color(hex: "#FF453A").opacity(0.9), in: Capsule())
                            .padding(14)
                    }
                    Spacer()
                }
                .allowsHitTesting(false)
            }

            // Left / Right hover navigation chevrons
            HStack {
                if canGoPrevious {
                    navigationChevron(systemName: "chevron.left") {
                        store.selectPrevious()
                    }
                    .opacity(isHoveringStage ? 1 : 0)
                }

                Spacer()

                if canGoNext {
                    navigationChevron(systemName: "chevron.right") {
                        store.selectNext()
                    }
                    .opacity(isHoveringStage ? 1 : 0)
                }
            }
            .padding(.horizontal, 16)
            .animation(.easeInOut(duration: 0.16), value: isHoveringStage)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .onHover { hovering in
            isHoveringStage = hovering
        }
    }

    private func zoomedCanvas(for photo: PhotoItem) -> some View {
        GeometryReader { _ in
            ZStack {
                if let image = fullResImage {
                    Image(nsImage: image)
                        .fixedSize()
                        .offset(panOffset)
                        .gesture(
                            DragGesture()
                                .onChanged { value in
                                    panOffset = CGSize(
                                        width: dragBaseOffset.width + value.translation.width,
                                        height: dragBaseOffset.height + value.translation.height
                                    )
                                }
                                .onEnded { _ in
                                    dragBaseOffset = panOffset
                                }
                        )
                        .onTapGesture(count: 2) {
                            store.isLoupeZoomed = false
                        }
                } else {
                    AsyncPhotoImageView(
                        url: photo.url,
                        maxPixelSize: 2400,
                        isPreview: true,
                        pipeline: store.imagePipeline,
                        contentMode: .fit
                    )
                    .opacity(0.55)

                    if isLoadingFullRes {
                        ProgressView("100%")
                            .controlSize(.regular)
                            .padding(12)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        }
        .task(id: photo.id) {
            isLoadingFullRes = true
            fullResImage = nil
            panOffset = .zero
            dragBaseOffset = .zero
            let decoded = await store.imagePipeline.fullResolution(for: photo.url)
            guard !Task.isCancelled else { return }
            fullResImage = decoded
            isLoadingFullRes = false
        }
    }

    private func navigationChevron(systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(colorScheme == .dark ? Color.white : Color.primary)
                .frame(width: 38, height: 38)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(
                    Circle().strokeBorder(
                        Color.primary.opacity(colorScheme == .dark ? 0.22 : 0.14),
                        lineWidth: 1
                    )
                )
                .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.35 : 0.12), radius: 4, y: 1)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Bottom Quick Culling Bar (Eyesight-Centered)

    private func bottomActionBar(for photo: PhotoItem) -> some View {
        let assignedTags = store.tags.filter { photo.tagIDs.contains($0.id) }
        let isZoomed = store.isLoupeZoomed || store.loupeZoomScale > 1.01
        let zoomLabel: String = {
            if store.isLoupeZoomed { return "1:1" }
            if store.loupeZoomScale > 1.01 { return "\(Int(round(store.loupeZoomScale * 100)))%" }
            return "100%"
        }()

        return HStack(spacing: 16) {
            // Centered Star Rating Bar (1-5)
            HStack(spacing: 4) {
                ForEach(1...5, id: \.self) { star in
                    Button {
                        store.toggleRating(star)
                    } label: {
                        Image(systemName: star <= photo.rating ? "star.fill" : "star")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(
                                star <= photo.rating
                                    ? Color(hex: "#FF9F0A")
                                    : Color.secondary.opacity(0.45)
                            )
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("\(star)★")
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Color.primary.opacity(0.05), in: Capsule())

            // Prominent Move to Trash / Reject Button
            if photo.isRejected {
                Button {
                    store.toggleReject()
                } label: {
                    Label(store.l10n.t("inspector.unreject"), systemImage: "trash.slash.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 4)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(hex: "#FF453A"))
                .controlSize(.small)
                .help("\(store.l10n.t("shortcut.global.reject")) (X)")
            } else {
                Button {
                    store.toggleReject()
                } label: {
                    Label(store.l10n.t("inspector.reject"), systemImage: "trash")
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 4)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("\(store.l10n.t("shortcut.global.reject")) (X)")
            }

            // Assigned Tag Pills (inline confirmation)
            if !assignedTags.isEmpty {
                Divider()
                    .frame(height: 16)

                HStack(spacing: 6) {
                    ForEach(assignedTags.prefix(4)) { tag in
                        HStack(spacing: 4) {
                            Circle()
                                .fill(Color(hex: tag.colorHex))
                                .frame(width: 6, height: 6)
                            Text(tag.name)
                                .font(.system(size: 11, weight: .medium))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color(hex: tag.colorHex).opacity(0.14), in: Capsule())
                    }
                    if assignedTags.count > 4 {
                        Text("+\(assignedTags.count - 4)")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
            }

            // Zoom Indicator & Quick Reset
            if isZoomed {
                Divider()
                    .frame(height: 16)

                HStack(spacing: 6) {
                    Text(zoomLabel)
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Color.accentColor)

                    Button {
                        store.resetLoupeZoom()
                    } label: {
                        Image(systemName: "arrow.down.right.and.arrow.up.left")
                            .font(.system(size: 11))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                    .help("Reset Zoom (Esc)")
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(.bar)
    }

    // MARK: - Bottom Filmstrip

    private var filmstripBar: some View {
        let photos = store.filteredPhotos
        return ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 8) {
                    ForEach(photos) { item in
                        FilmstripThumbnailCell(
                            photo: item,
                            isSelected: store.selectedPhotoID == item.id,
                            pipeline: store.imagePipeline
                        ) {
                            store.selectPhoto(id: item.id)
                        }
                        .id(item.id)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .frame(height: 74)
            .background(Color(nsColor: .controlBackgroundColor))
            .onAppear {
                if let id = store.selectedPhotoID {
                    proxy.scrollTo(id, anchor: .center)
                }
            }
            .onChange(of: store.selectedPhotoID) { _, newID in
                guard let newID else { return }
                withAnimation(.easeInOut(duration: 0.18)) {
                    proxy.scrollTo(newID, anchor: .center)
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "photo")
                .font(.system(size: 36, weight: .light))
                .foregroundStyle(.secondary)
            Text(store.l10n.t("inspector.no_selection"))
                .font(.headline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func resetZoomState() {
        fullResImage = nil
        isLoadingFullRes = false
        panOffset = .zero
        dragBaseOffset = .zero
    }

    private func localized(_ key: String, en: String, zh: String) -> String {
        let translated = store.l10n.t(key)
        if translated != key {
            return translated
        }
        return store.l10n.effectiveLanguageCode == "zh-Hans" ? zh : en
    }
}

// MARK: - Filmstrip Thumbnail Cell

private struct FilmstripThumbnailCell: View {
    let photo: PhotoItem
    let isSelected: Bool
    let pipeline: ImagePipeline
    let onSelect: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            (colorScheme == .dark ? Color(white: 0.14) : Color(white: 0.88))

            AsyncPhotoImageView(
                url: photo.url,
                maxPixelSize: 160,
                isPreview: false,
                pipeline: pipeline,
                contentMode: .fill
            )
            .frame(width: 72, height: 54)
            .clipped()

            if photo.isRejected {
                Color.black.opacity(colorScheme == .dark ? 0.5 : 0.35)
            }

            VStack {
                HStack {
                    Spacer()
                    if photo.isRejected {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(Color(hex: "#FF453A"))
                            .padding(3)
                    }
                }
                Spacer()
                if photo.rating > 0 {
                    HStack(spacing: 1) {
                        Image(systemName: "star.fill")
                            .font(.system(size: 8))
                            .foregroundStyle(Color(hex: "#FF9F0A"))
                        Text("\(photo.rating)")
                            .font(.system(size: 8.5, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(Color.black.opacity(0.68), in: Capsule())
                    .padding(.bottom, 3)
                }
            }
        }
        .frame(width: 72, height: 54)
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .strokeBorder(
                    isSelected ? Color.accentColor : Color.primary.opacity(0.15),
                    lineWidth: isSelected ? 2.5 : 1
                )
        )
        .contentShape(Rectangle())
        .onTapGesture {
            onSelect()
        }
    }
}
