import SwiftUI
import PicPickerCore

public struct DeleteRejectedSheet: View {
    @Bindable var store: LibraryStore
    @Environment(\.dismiss) private var dismiss

    @State private var isTrashing: Bool = false
    @State private var resultBanner: (message: String, isPartialFailure: Bool)?

    public init(store: LibraryStore) {
        self.store = store
    }

    private var rejectedPhotos: [PhotoItem] {
        store.rejectedPhotos
    }

    private var formattedReclaimableSpace: String {
        ByteCountFormatter.string(fromByteCount: store.rejectedTotalBytes, countStyle: .file)
    }

    private var isChinese: Bool {
        store.l10n.effectiveLanguageCode == "zh-Hans"
    }

    public var body: some View {
        VStack(spacing: 0) {
            headerView
            Divider()

            VStack(spacing: 12) {
                recoverableNoticeBanner

                if let banner = resultBanner {
                    resultStatusBanner(message: banner.message, isPartialFailure: banner.isPartialFailure)
                }

                if rejectedPhotos.isEmpty {
                    emptyStateView
                } else {
                    rejectedListView
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()
            footerView
        }
        .frame(width: 560, height: 480)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Header
    private var headerView: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Color.red.opacity(0.14))
                    .frame(width: 40, height: 40)
                Image(systemName: "trash.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(.red)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(store.l10n.t("trash.title"))
                    .font(.headline)
                Text(store.l10n.t("trash.subtitle"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if !rejectedPhotos.isEmpty {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(store.l10n.t("trash.count_summary", rejectedPhotos.count))
                        .font(.subheadline.weight(.semibold))
                    Text(store.l10n.t("trash.reclaim_space", formattedReclaimableSpace))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }

    // MARK: - Banners
    private var recoverableNoticeBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "info.circle.fill")
                .foregroundStyle(.blue)
            Text(store.l10n.t("trash.warning_recoverable"))
                .font(.caption)
                .foregroundStyle(.primary)
            Spacer()
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.blue.opacity(0.1))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.blue.opacity(0.22), lineWidth: 0.75)
        )
    }

    private func resultStatusBanner(message: String, isPartialFailure: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: isPartialFailure ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(isPartialFailure ? .orange : .green)
            Text(message)
                .font(.subheadline.weight(.medium))
            Spacer()
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill((isPartialFailure ? Color.orange : Color.green).opacity(0.14))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder((isPartialFailure ? Color.orange : Color.green).opacity(0.3), lineWidth: 0.75)
        )
    }

    // MARK: - Empty State & List
    private var emptyStateView: some View {
        VStack(spacing: 10) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 36))
                .foregroundStyle(.secondary)
            Text(store.l10n.t("trash.empty_state"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var rejectedListView: some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                ForEach(rejectedPhotos) { photo in
                    HStack(spacing: 12) {
                        AsyncPhotoImageView(
                            url: photo.url,
                            maxPixelSize: 160,
                            isPreview: false,
                            pipeline: store.imagePipeline,
                            contentMode: .fill
                        )
                        .frame(width: 56, height: 42)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.75)
                        )

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(photo.fileName)
                                    .font(.subheadline.weight(.medium))
                                    .lineLimit(1)
                                    .truncationMode(.middle)

                                if let badge = photo.badgeLabel {
                                    Text(badge)
                                        .font(.system(size: 9, weight: .bold))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1.5)
                                        .background(
                                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                                .fill((photo.isRAWPaired ? Color.accentColor : Color.orange).opacity(0.18))
                                        )
                                        .foregroundStyle(photo.isRAWPaired ? Color.accentColor : Color.orange)
                                }
                            }

                            HStack(spacing: 6) {
                                Text(photo.formattedTotalFileSize)
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)

                                if photo.isRAWPaired {
                                    Text(isChinese ? "· RAW + JPEG 将一并移至废纸篓" : "· RAW + JPEG trashed together")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                        }

                        Spacer()

                        Button {
                            store.toggleReject(for: photo.id)
                        } label: {
                            Label(store.l10n.t("inspector.unreject"), systemImage: "arrow.uturn.backward")
                                .font(.caption)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(isTrashing)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color(nsColor: .controlBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                    )
                }
            }
        }
    }

    // MARK: - Footer
    private var footerView: some View {
        HStack {
            if isTrashing {
                ProgressView()
                    .controlSize(.small)
                Text(isChinese ? "正在移至废纸篓…" : "Moving to Trash…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button(store.l10n.t("trash.cancel_button")) {
                dismiss()
            }
            .keyboardShortcut(.cancelAction)
            .disabled(isTrashing)

            Button(role: .destructive) {
                performTrash()
            } label: {
                Label(store.l10n.t("trash.confirm_button"), systemImage: "trash")
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .disabled(rejectedPhotos.isEmpty || isTrashing)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    // MARK: - Action
    private func performTrash() {
        guard !isTrashing, !rejectedPhotos.isEmpty else { return }
        isTrashing = true
        resultBanner = nil

        Task {
            let result = await store.trashAllRejected()
            isTrashing = false

            let trashedCount = result.trashedIDs.count
            let failedCount = result.failures.count

            if failedCount == 0 {
                let message = store.l10n.t("trash.result_success", trashedCount)
                resultBanner = (message, false)
                try? await Task.sleep(for: .milliseconds(1100))
                dismiss()
            } else {
                let message = store.l10n.t("trash.result_partial", trashedCount, failedCount)
                resultBanner = (message, true)
            }
        }
    }
}
