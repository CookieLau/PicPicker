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

    public var body: some View {
        VStack(spacing: 0) {
            headerView
            Divider()

            Form {
                // Language Section
                Section {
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
                    Toggle(store.l10n.t("settings.scan_subfolders"), isOn: scanSubfoldersBinding)
                    Toggle(store.l10n.t("settings.auto_advance_rate"), isOn: autoAdvanceRateBinding)
                    Toggle(store.l10n.t("settings.auto_advance_reject"), isOn: autoAdvanceRejectBinding)
                }
            }
            .formStyle(.grouped)

            Divider()
            footerView
        }
        .frame(width: 480, height: 480)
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
