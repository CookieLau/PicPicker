import PicPickerCore
import SwiftUI

/// Side-by-side 2-up comparison view for picking the sharpest shot between a champion and challengers.
struct CompareView: View {
    @Bindable var store: LibraryStore
    @Environment(\.colorScheme) private var colorScheme

    private var stageContainerBackground: Color {
        colorScheme == .dark ? Color(white: 0.08) : Color(white: 0.92)
    }

    var body: some View {
        VStack(spacing: 0) {
            topControlBar
            Divider()

            if store.selectedPhoto == nil && store.compareSecondaryPhoto == nil {
                emptyHintView
            } else {
                HStack(spacing: 10) {
                    ComparePhotoPane(
                        title: "A",
                        photo: store.selectedPhoto,
                        isPrimary: true,
                        store: store
                    )

                    ComparePhotoPane(
                        title: "B",
                        photo: store.compareSecondaryPhoto,
                        isPrimary: false,
                        store: store
                    )
                }
                .padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(stageContainerBackground)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Top Control Bar

    private var topControlBar: some View {
        let list = store.filteredPhotos
        let candidateIndexText: String = {
            guard let secID = store.compareSecondaryPhotoID,
                  let idx = list.firstIndex(where: { $0.id == secID }) else {
                return "— / \(list.count)"
            }
            return "\(idx + 1) / \(list.count)"
        }()

        return HStack(spacing: 12) {
            Label(store.l10n.t("compare.title"), systemImage: "rectangle.split.2x1")
                .font(.system(size: 13, weight: .semibold))

            Spacer(minLength: 8)

            // Quick Keep Left / Keep Right actions
            if let left = store.selectedPhoto, let right = store.compareSecondaryPhoto {
                Button {
                    if !right.isRejected {
                        store.toggleReject(for: right.id)
                    }
                    stepSecondaryPhoto(delta: 1)
                } label: {
                    Label(store.l10n.t("compare.pick_left"), systemImage: "checkmark.circle")
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button {
                    if !left.isRejected {
                        store.toggleReject(for: left.id)
                    }
                    store.swapComparePhotos()
                    stepSecondaryPhoto(delta: 1)
                } label: {
                    Label(store.l10n.t("compare.pick_right"), systemImage: "checkmark.circle")
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            // Swap Left/Right button
            Button {
                store.swapComparePhotos()
            } label: {
                Label(store.l10n.t("compare.swap"), systemImage: "arrow.left.arrow.right")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(store.selectedPhoto == nil || store.compareSecondaryPhoto == nil)

            Divider()
                .frame(height: 16)

            // Right Candidate quick prev/next navigation
            HStack(spacing: 6) {
                Text("B:")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)

                Button {
                    stepSecondaryPhoto(delta: -1)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(list.count < 2)

                Text(candidateIndexText)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 46)

                Button {
                    stepSecondaryPhoto(delta: 1)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(list.count < 2)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private var emptyHintView: some View {
        VStack(spacing: 10) {
            Image(systemName: "rectangle.split.2x1")
                .font(.system(size: 38, weight: .light))
                .foregroundStyle(.secondary)
            Text(store.l10n.t("compare.select_hint"))
                .font(.headline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Advances or rewinds the Right candidate photo while skipping the Left champion when possible.
    private func stepSecondaryPhoto(delta: Int) {
        let list = store.filteredPhotos
        guard list.count > 1 else { return }

        let currentIndex: Int = {
            if let secID = store.compareSecondaryPhotoID,
               let idx = list.firstIndex(where: { $0.id == secID }) {
                return idx
            }
            return store.selectedFilteredIndex ?? 0
        }()

        var nextIndex = (currentIndex + delta + list.count) % list.count
        if list[nextIndex].id == store.selectedPhotoID {
            nextIndex = (nextIndex + delta + list.count) % list.count
        }
        store.compareSecondaryPhotoID = list[nextIndex].id
    }
}

// MARK: - Single Compare Pane

private struct ComparePhotoPane: View {
    let title: String
    let photo: PhotoItem?
    let isPrimary: Bool
    @Bindable var store: LibraryStore
    @Environment(\.colorScheme) private var colorScheme

    private var paneStageBackground: Color {
        colorScheme == .dark ? Color(white: 0.06) : Color(white: 0.95)
    }

    var body: some View {
        VStack(spacing: 0) {
            if let photo {
                ZStack {
                    paneStageBackground

                    AsyncPhotoImageView(
                        url: photo.url,
                        maxPixelSize: 1800,
                        isPreview: true,
                        pipeline: store.imagePipeline,
                        contentMode: .fit
                    )
                    .padding(8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if photo.isRejected {
                        Color.black.opacity(colorScheme == .dark ? 0.38 : 0.26)
                            .allowsHitTesting(false)
                    }

                    // Top corner badges
                    VStack {
                        HStack {
                            Text(title)
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(
                                    (isPrimary ? Color.accentColor : Color.secondary).opacity(0.88),
                                    in: Capsule()
                                )

                            if let badge = photo.badgeLabel {
                                Text(badge)
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 3)
                                    .background(
                                        (photo.isRAWPaired ? Color.teal : Color.orange).opacity(0.88),
                                        in: Capsule()
                                    )
                            }

                            Spacer()

                            if photo.isRejected {
                                Label(store.l10n.t("sidebar.rejected"), systemImage: "xmark.circle.fill")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color(hex: "#FF453A").opacity(0.9), in: Capsule())
                            }
                        }
                        .padding(10)
                        Spacer()
                    }
                    .allowsHitTesting(false)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()

                paneFooter(for: photo)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "photo")
                        .font(.system(size: 30, weight: .light))
                        .foregroundStyle(.secondary)
                    Text(store.l10n.t("compare.select_hint"))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .controlBackgroundColor).opacity(colorScheme == .dark ? 0.35 : 0.75))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(
                    isPrimary
                        ? Color.accentColor.opacity(0.75)
                        : Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.12),
                    lineWidth: isPrimary ? 1.5 : 1
                )
        )
    }

    private func paneFooter(for photo: PhotoItem) -> some View {
        let assignedTags = store.tags.filter { photo.tagIDs.contains($0.id) }

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(photo.fileName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Text(photo.formattedTotalFileSize)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)

                Spacer(minLength: 4)

                // Interactive 5-star buttons
                HStack(spacing: 2) {
                    ForEach(1...5, id: \.self) { star in
                        Button {
                            store.toggleRating(star, for: photo.id)
                        } label: {
                            Image(systemName: star <= photo.rating ? "star.fill" : "star")
                                .font(.system(size: 12))
                                .foregroundStyle(
                                    star <= photo.rating
                                        ? Color(hex: "#FF9F0A")
                                        : Color.secondary.opacity(0.45)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Reject toggle button
                Button {
                    store.toggleReject(for: photo.id)
                } label: {
                    Image(systemName: photo.isRejected ? "xmark.circle.fill" : "xmark.circle")
                        .font(.system(size: 13))
                        .foregroundStyle(photo.isRejected ? Color(hex: "#FF453A") : .secondary)
                }
                .buttonStyle(.plain)
                .help(store.l10n.t(photo.isRejected ? "inspector.unreject" : "inspector.reject"))
            }

            if !assignedTags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(assignedTags) { tag in
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(Color(hex: tag.colorHex))
                                    .frame(width: 6, height: 6)
                                Text(tag.name)
                                    .font(.system(size: 10.5, weight: .medium))
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Color(hex: tag.colorHex).opacity(0.16), in: Capsule())
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color(nsColor: .controlBackgroundColor))
    }
}
