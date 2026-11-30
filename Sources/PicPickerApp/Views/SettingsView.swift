import SwiftUI
import PicPickerCore

public struct SettingsView: View {
    @Bindable var store: LibraryStore
    @Environment(\.dismiss) private var dismiss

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

    private var appearanceBinding: Binding<AppAppearance> {
        Binding(
            get: { store.settings.appearance },
            set: { newValue in
                store.updateSettings { $0.appearance = newValue }
            }
        )
    }

    private var languageBinding: Binding<AppLanguage> {
        Binding(
            get: { store.settings.language },
            set: { newValue in
                store.updateSettings { $0.language = newValue }
            }
        )
    }

    private var thumbnailCacheBinding: Binding<Double> {
        Binding(
            get: { Double(store.settings.thumbnailCacheLimitMB) },
            set: { newValue in
                store.updateSettings { $0.thumbnailCacheLimitMB = Int(newValue.rounded()) }
            }
        )
    }

    private var previewCacheBinding: Binding<Double> {
        Binding(
            get: { Double(store.settings.previewCacheLimitMB) },
            set: { newValue in
                store.updateSettings { $0.previewCacheLimitMB = Int(newValue.rounded()) }
            }
        )
    }

    private var showMemoryBinding: Binding<Bool> {
        Binding(
            get: { store.settings.showMemoryInStatusBar },
            set: { newValue in
                store.updateSettings { $0.showMemoryInStatusBar = newValue }
            }
        )
    }

    private var scanSubfoldersBinding: Binding<Bool> {
        Binding(
            get: { store.settings.scanSubfolders },
            set: { newValue in
                store.updateSettings { $0.scanSubfolders = newValue }
            }
        )
    }

    private var pairRAWWithJPEGBinding: Binding<Bool> {
        Binding(
            get: { store.settings.pairRAWWithJPEG },
            set: { newValue in
                store.updateSettings { $0.pairRAWWithJPEG = newValue }
                if store.currentFolderURL != nil {
                    Task {
                        await store.reloadCurrentFolder()
                    }
                }
            }
        )
    }

    private var autoAdvanceRateBinding: Binding<Bool> {
        Binding(
            get: { store.settings.autoAdvanceAfterRate },
            set: { newValue in
                store.updateSettings { $0.autoAdvanceAfterRate = newValue }
            }
        )
    }

    private var autoAdvanceRejectBinding: Binding<Bool> {
        Binding(
            get: { store.settings.autoAdvanceAfterReject },
            set: { newValue in
                store.updateSettings { $0.autoAdvanceAfterReject = newValue }
            }
        )
    }

    private var readEmbeddedStarsBinding: Binding<Bool> {
        Binding(
            get: { store.settings.readEmbeddedStarsOnOpen },
            set: { newValue in
                store.updateSettings { $0.readEmbeddedStarsOnOpen = newValue }
            }
        )
    }

    public var body: some View {
        VStack(spacing: 0) {
            headerView
            Divider()

            Form {
                // Appearance & Language Section
                Section {
                    Picker(tr("settings.appearance", en: "Appearance", zh: "外观主题"), selection: appearanceBinding) {
                        Text(tr("settings.appearance.system", en: "System", zh: "跟随系统"))
                            .tag(AppAppearance.system)
                        Text(tr("settings.appearance.light", en: "Light", zh: "浅色"))
                            .tag(AppAppearance.light)
                        Text(tr("settings.appearance.dark", en: "Dark", zh: "深色"))
                            .tag(AppAppearance.dark)
                    }
                    .pickerStyle(.segmented)

                    Picker(store.l10n.t("settings.language"), selection: languageBinding) {
                        Text(store.l10n.t("settings.language.system"))
                            .tag(AppLanguage.system)
                        Text(store.l10n.t("settings.language.en"))
                            .tag(AppLanguage.english)
                        Text(store.l10n.t("settings.language.zh"))
                            .tag(AppLanguage.simplifiedChinese)
                    }
                    .pickerStyle(.segmented)
                }

                // Memory & Cache Section
                Section(store.l10n.t("settings.memory_section")) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(store.l10n.t("settings.thumb_cache_mb"))
                            Spacer()
                            Text("\(store.settings.thumbnailCacheLimitMB) MB")
                                .font(.callout.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: thumbnailCacheBinding, in: 30...250, step: 10)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(store.l10n.t("settings.preview_cache_mb"))
                            Spacer()
                            Text("\(store.settings.previewCacheLimitMB) MB")
                                .font(.callout.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: previewCacheBinding, in: 50...400, step: 10)
                    }

                    Toggle(store.l10n.t("settings.show_memory"), isOn: showMemoryBinding)

                    HStack {
                        Label(
                            store.l10n.t("status.memory_usage", store.memoryFootprintText.isEmpty ? "—" : store.memoryFootprintText),
                            systemImage: "memorychip"
                        )
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)

                        Spacer()

                        Button(store.l10n.t("settings.clear_cache")) {
                            store.clearImageCaches()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    Text(store.l10n.t("settings.memory_tip"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                // Workflow Section
                Section(store.l10n.t("settings.workflow_section")) {
                    Toggle(
                        tr("settings.pair_raw_jpeg", en: "Group RAW + JPEG pairs", zh: "自动合并 RAW + JPEG 同名配对"),
                        isOn: pairRAWWithJPEGBinding
                    )
                    Text(
                        tr(
                            "settings.pair_raw_jpeg_tip",
                            en: "Shows matching RAW and JPEG files as one item; rating, tagging, and trashing apply to both.",
                            zh: "将同名 RAW 与 JPEG 合并为一条记录展示；星级、标签与废片操作将同时生效。"
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)

                    Toggle(store.l10n.t("settings.scan_subfolders"), isOn: scanSubfoldersBinding)
                    Toggle(store.l10n.t("settings.auto_advance_rate"), isOn: autoAdvanceRateBinding)
                    Toggle(store.l10n.t("settings.auto_advance_reject"), isOn: autoAdvanceRejectBinding)

                    Toggle(
                        tr(
                            "settings.read_embedded_stars",
                            en: "Read in-camera / embedded stars when opening folder",
                            zh: "打开文件夹时自动读取相机机内/内嵌星级"
                        ),
                        isOn: readEmbeddedStarsBinding
                    )
                    Text(
                        tr(
                            "settings.read_embedded_stars_tip",
                            en: "Inherits existing XMP/EXIF star ratings from photos not yet recorded in .picpicker.json.",
                            zh: "对尚未记录在 .picpicker.json 中的照片，自动继承其内嵌的 XMP/EXIF 星级。"
                        )
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)

            Divider()
            footerView
        }
        .frame(width: 480, height: 540)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            store.refreshMemoryFootprint()
        }
    }

    private var headerView: some View {
        HStack(spacing: 10) {
            Image(systemName: "gearshape.fill")
                .font(.system(size: 20))
                .foregroundStyle(.tint)
            Text(store.l10n.t("settings.title"))
                .font(.headline)
            Spacer()
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    private var footerView: some View {
        HStack {
            Spacer()
            Button(isChinese ? "完成" : "Done") {
                dismiss()
            }
            .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }
}
