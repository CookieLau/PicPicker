import AppKit
import PicPickerCore
import SwiftUI

/// Left sidebar providing search, quick library presets, star rating filters,
/// reject visibility filters, and grouped tag filtering.
public struct SidebarView: View {
    @Bindable public var store: LibraryStore

    public init(store: LibraryStore) {
        self.store = store
    }

    private var l10n: LocalizationManager { store.l10n }

    public var body: some View {
        VStack(spacing: 0) {
            if let folder = store.currentFolderURL {
                currentFolderHeader(folder)
                    .padding(.horizontal, 12)
                    .padding(.top, 10)
                    .padding(.bottom, 6)
            }

            searchBar
                .padding(.horizontal, 12)
                .padding(.top, store.currentFolderURL == nil ? 12 : 4)
                .padding(.bottom, 8)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    libraryPresetsSection
                    ratingFilterSection
                    rejectFilterSection
                    tagsSection
                }
                .padding(12)
            }

            if store.filter.isActive {
                Divider()
                Button {
                    store.filter.reset()
                } label: {
                    Label(l10n.t("sidebar.reset_filters"), systemImage: "arrow.counterclockwise")
                        .font(.system(size: 12, weight: .medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .padding(12)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onChange(of: filterCriteriaKey) { _, _ in
            store.handleFilterChanged(switchToGrid: true)
        }
    }

    /// Captures all filter criteria (excluding sort order) so changing any filter
    /// jumps back to Grid View and reconciles selection cleanly.
    private var filterCriteriaKey: String {
        let f = store.filter
        let selectedTags = f.selectedTagIDs.map(\.uuidString).sorted().joined(separator: ",")
        let excludedTags = f.excludedTagIDs.map(\.uuidString).sorted().joined(separator: ",")
        return "\(f.ratingMode.rawValue)|\(f.ratingValue)|\(f.rejectMode.rawValue)|\(f.tagMatchMode.rawValue)|\(selectedTags)|\(excludedTags)|\(f.searchText)"
    }

    // MARK: - Current Folder Header

    private func currentFolderHeader(_ folder: URL) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "folder.fill")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

            Text(folder.lastPathComponent)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                NSWorkspace.shared.activateFileViewerSelecting([folder])
            } label: {
                Image(systemName: "arrow.up.forward.square")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help(folder.path)
        }
        .help(folder.path)
    }

    // MARK: - Search Bar

    private var searchBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

            TextField(l10n.t("sidebar.search_placeholder"), text: $store.filter.searchText)
                .textFieldStyle(.plain)
                .font(.system(size: 12))

            if !store.filter.searchText.isEmpty {
                Button {
                    store.filter.searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
        )
    }

    // MARK: - Library Presets

    private var libraryPresetsSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            sectionHeader(l10n.t("sidebar.library"))

            presetRow(
                title: l10n.t("sidebar.all_photos"),
                icon: "photo.on.rectangle.angled",
                count: store.allPhotos.count,
                accent: .accentColor,
                isSelected: store.filter.ratingMode == .any
                    && store.filter.rejectMode == .all
                    && store.filter.selectedTagIDs.isEmpty
            ) {
                store.filter.ratingMode = .any
                store.filter.rejectMode = .all
            }

            presetRow(
                title: l10n.t("sidebar.unrated"),
                icon: "star.slash",
                count: store.unratedCount,
                accent: .secondary,
                isSelected: store.filter.ratingMode == .unrated
                    && store.filter.rejectMode == .excludeRejected
            ) {
                store.filter.ratingMode = .unrated
                store.filter.rejectMode = .excludeRejected
            }

            presetRow(
                title: l10n.t("sidebar.rated"),
                icon: "star.fill",
                count: store.ratedCount,
                accent: Color(hex: "#FF9F0A"),
                isSelected: store.filter.ratingMode == .atLeast
                    && store.filter.ratingValue == 1
                    && store.filter.rejectMode == .all
            ) {
                store.filter.ratingMode = .atLeast
                store.filter.ratingValue = 1
                store.filter.rejectMode = .all
            }

            presetRow(
                title: l10n.t("sidebar.rejected"),
                icon: "xmark.circle.fill",
                count: store.rejectedPhotos.count,
                accent: Color(hex: "#FF453A"),
                isSelected: store.filter.rejectMode == .onlyRejected
            ) {
                store.filter.ratingMode = .any
                store.filter.rejectMode = .onlyRejected
            }
        }
    }

    private func presetRow(
        title: String,
        icon: String,
        count: Int,
        accent: Color,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            action()
            store.handleFilterChanged(switchToGrid: true)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .foregroundStyle(isSelected ? accent : accent.opacity(0.8))
                    .frame(width: 16)

                Text(title)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? Color.primary : Color.primary.opacity(0.88))
                    .lineLimit(1)

                Spacer()

                Text("\(count)")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        Capsule()
                            .fill(isSelected ? accent.opacity(0.22) : Color.primary.opacity(0.07))
                    )
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isSelected ? Color.primary.opacity(0.09) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Rating Filter

    private var ratingFilterSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader(l10n.t("sidebar.rating_filter"))

            Picker("", selection: $store.filter.ratingMode) {
                Text(l10n.t("sidebar.rating_any")).tag(RatingFilterMode.any)
                if store.filter.ratingValue < 5 {
                    Text(l10n.t("sidebar.rating_at_least", store.filter.ratingValue)).tag(RatingFilterMode.atLeast)
                }
                Text(l10n.t("sidebar.rating_exact", store.filter.ratingValue)).tag(RatingFilterMode.exact)
                Text(l10n.t("sidebar.rating_unrated")).tag(RatingFilterMode.unrated)
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .controlSize(.small)
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 4) {
                ForEach(1...5, id: \.self) { star in
                    let isLit = isStarLit(star)
                    Button {
                        if star == 5 {
                            store.filter.ratingMode = .exact
                        } else if store.filter.ratingMode == .any || store.filter.ratingMode == .unrated {
                            store.filter.ratingMode = .atLeast
                        }
                        store.filter.ratingValue = star
                    } label: {
                        Image(systemName: isLit ? "star.fill" : "star")
                            .font(.system(size: 14))
                            .foregroundStyle(isLit ? Color(hex: "#FF9F0A") : Color.secondary.opacity(0.5))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(Color.primary.opacity(isLit ? 0.09 : 0.04))
                            )
                    }
                    .buttonStyle(.plain)
                    .help("\(star)★ (\(store.countForRating(star)))")
                }
            }
        }
    }

    private func isStarLit(_ star: Int) -> Bool {
        switch store.filter.ratingMode {
        case .any, .unrated:
            return false
        case .atLeast:
            return star <= store.filter.ratingValue
        case .exact:
            return star <= store.filter.ratingValue
        }
    }

    // MARK: - Reject Filter

    private var rejectFilterSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader(l10n.t("sidebar.reject_filter"))

            Picker("", selection: $store.filter.rejectMode) {
                Text(l10n.t("sidebar.reject_all")).tag(RejectFilterMode.all)
                Text(l10n.t("sidebar.reject_hide")).tag(RejectFilterMode.excludeRejected)
                Text(l10n.t("sidebar.reject_only")).tag(RejectFilterMode.onlyRejected)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .controlSize(.small)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Tags Section

    private var tagsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                sectionHeader(l10n.t("sidebar.tags"))
                Spacer()
                Picker("", selection: $store.filter.tagMatchMode) {
                    Text(l10n.t("sidebar.tag_match_all")).tag(TagMatchMode.all)
                    Text(l10n.t("sidebar.tag_match_any")).tag(TagMatchMode.any)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .controlSize(.mini)
                .frame(width: 136)
            }

            ForEach(TagCategory.allCases) { category in
                let categoryTags = store.tags.filter { $0.category == category }
                if !categoryTags.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(l10n.t(category.localizationKey))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .textCase(.uppercase)
                            .padding(.horizontal, 4)
                            .padding(.top, 2)

                        ForEach(categoryTags) { tag in
                            tagRow(tag)
                        }
                    }
                }
            }

            Button {
                store.showTagManager = true
            } label: {
                Label(l10n.t("sidebar.manage_tags"), systemImage: "tag.circle")
                    .font(.system(size: 12, weight: .medium))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .padding(.top, 4)
        }
    }

    private func tagRow(_ tag: PhotoTag) -> some View {
        let isSelected = store.filter.selectedTagIDs.contains(tag.id)
        let count = store.countForTag(tag.id)

        return Button {
            if isSelected {
                store.filter.selectedTagIDs.remove(tag.id)
            } else {
                store.filter.selectedTagIDs.insert(tag.id)
            }
        } label: {
            HStack(spacing: 7) {
                Circle()
                    .fill(Color(hex: tag.colorHex))
                    .frame(width: 8, height: 8)

                Text(tag.name)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? Color.primary : Color.primary.opacity(0.88))
                    .lineLimit(1)

                Spacer()

                if let shortcut = tag.shortcutKey, !shortcut.isEmpty {
                    Text(shortcut.uppercased())
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(Color.primary.opacity(0.07))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.75)
                        )
                }

                Text("\(count)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .frame(minWidth: 20, alignment: .trailing)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isSelected ? Color(hex: tag.colorHex).opacity(0.22) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(isSelected ? Color(hex: tag.colorHex).opacity(0.55) : Color.clear, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Helpers

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .textCase(.uppercase)
            .tracking(0.5)
    }
}
