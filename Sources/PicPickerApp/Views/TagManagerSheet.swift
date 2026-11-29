import SwiftUI
import PicPickerCore

public struct TagManagerSheet: View {
    @Bindable var store: LibraryStore
    @Environment(\.dismiss) private var dismiss

    private static let colorPalette: [String] = [
        "#34C759", "#0A84FF", "#FF9F0A", "#FF375F", "#BF5AF2",
        "#64D2FF", "#FF6B6B", "#5E5CE6", "#FFD60A", "#30D158"
    ]

    @State private var editingTagID: UUID?
    @State private var draftName: String = ""
    @State private var draftCategory: TagCategory = .scene
    @State private var draftColorHex: String = "#34C759"
    @State private var draftShortcut: String = ""

    public init(store: LibraryStore) {
        self.store = store
    }

    private var isChinese: Bool {
        store.l10n.effectiveLanguageCode == "zh-Hans"
    }

    private var validationResult: ShortcutValidationResult {
        ShortcutValidator.validate(
            draftShortcut,
            forTagID: editingTagID,
            existingTags: store.tags
        )
    }

    private var canSave: Bool {
        let trimmedName = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return false }
        switch validationResult {
        case .valid, .empty:
            return true
        case .invalidCharacter, .reservedByGlobal, .conflictWithTag:
            return false
        }
    }

    private var validationFeedback: (message: String, isError: Bool)? {
        let normalizedKey = ShortcutValidator.normalize(draftShortcut)?.uppercased() ?? draftShortcut.uppercased()
        switch validationResult {
        case .empty:
            return nil
        case .valid:
            let msg = isChinese
                ? "按键“\(normalizedKey)”可用"
                : "Key \"\(normalizedKey)\" is available"
            return (msg, false)
        case .invalidCharacter:
            return (store.l10n.t("shortcut.invalid_char"), true)
        case .reservedByGlobal:
            return (store.l10n.t("shortcut.reserved", normalizedKey), true)
        case .conflictWithTag(let tagName):
            return (store.l10n.t("shortcut.conflict", normalizedKey, tagName), true)
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            headerView
            Divider()

            HStack(spacing: 0) {
                tagListPane
                    .frame(width: 310)
                Divider()
                editorPane
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            Divider()
            footerView
        }
        .frame(width: 640, height: 520)
    }

    // MARK: - Header
    private var headerView: some View {
        HStack(spacing: 12) {
            Image(systemName: "tag.circle.fill")
                .font(.system(size: 24))
                .foregroundStyle(.tint)

            VStack(alignment: .leading, spacing: 2) {
                Text(store.l10n.t("tag.manager_title"))
                    .font(.headline)
                Text(store.l10n.t("tag.manager_subtitle"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                resetDraft()
            } label: {
                Label(store.l10n.t("tag.add_new"), systemImage: "plus")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }

    // MARK: - Left Tag List
    private var tagListPane: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                ForEach(TagCategory.allCases) { category in
                    let categoryTags = store.tags.filter { $0.category == category }
                    if !categoryTags.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(store.l10n.t(category.localizationKey))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .textCase(.uppercase)
                                Spacer()
                                Text("\(categoryTags.count)")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, 6)

                            ForEach(categoryTags) { tag in
                                tagRow(tag)
                            }
                        }
                    }
                }
            }
            .padding(12)
        }
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.45))
    }

    private func tagRow(_ tag: PhotoTag) -> some View {
        let isSelected = editingTagID == tag.id
        return HStack(spacing: 8) {
            Circle()
                .fill(Color(hex: tag.colorHex))
                .frame(width: 10, height: 10)

            VStack(alignment: .leading, spacing: 1) {
                Text(tag.name)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Text(store.l10n.t(tag.category.localizationKey))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 4)

            if let key = tag.shortcutKey, !key.isEmpty {
                Text(key.uppercased())
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.primary.opacity(0.08))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.18), lineWidth: 0.75)
                    )
            } else {
                Text(store.l10n.t("tag.no_shortcut"))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            Button {
                beginEditing(tag)
            } label: {
                Image(systemName: "pencil")
                    .font(.caption)
            }
            .buttonStyle(.borderless)
            .help(store.l10n.t("tag.edit"))

            Button(role: .destructive) {
                deleteTag(tag)
            } label: {
                Image(systemName: "trash")
                    .font(.caption)
                    .foregroundStyle(.red.opacity(0.85))
            }
            .buttonStyle(.borderless)
            .help(store.l10n.t("tag.delete"))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.16) : Color(nsColor: .windowBackgroundColor).opacity(0.6))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(isSelected ? Color.accentColor.opacity(0.6) : Color.primary.opacity(0.06), lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            beginEditing(tag)
        }
    }

    // MARK: - Right Editor Pane
    private var editorPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text(editingTagID == nil ? store.l10n.t("tag.add_new") : store.l10n.t("tag.edit"))
                        .font(.headline)
                    Spacer()
                    if editingTagID != nil {
                        Button(isChinese ? "取消编辑" : "Cancel Edit") {
                            resetDraft()
                        }
                        .buttonStyle(.link)
                        .font(.caption)
                    }
                }

                // Name field
                VStack(alignment: .leading, spacing: 6) {
                    Text(store.l10n.t("tag.name_placeholder"))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    TextField(store.l10n.t("tag.name_placeholder"), text: $draftName)
                        .textFieldStyle(.roundedBorder)
                }

                // Category picker
                VStack(alignment: .leading, spacing: 6) {
                    Text(isChinese ? "分类" : "Category")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Picker("", selection: $draftCategory) {
                        ForEach(TagCategory.allCases) { category in
                            Text(store.l10n.t(category.localizationKey))
                                .tag(category)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                // Color swatch palette
                VStack(alignment: .leading, spacing: 8) {
                    Text(store.l10n.t("tag.color_label"))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)

                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(26), spacing: 10), count: 5), alignment: .leading, spacing: 10) {
                        ForEach(Self.colorPalette, id: \.self) { hex in
                            let selected = draftColorHex.caseInsensitiveCompare(hex) == .orderedSame
                            Button {
                                draftColorHex = hex
                            } label: {
                                ZStack {
                                    Circle()
                                        .fill(Color(hex: hex))
                                        .frame(width: 24, height: 24)
                                    if selected {
                                        Circle()
                                            .strokeBorder(Color.primary, lineWidth: 2)
                                            .frame(width: 30, height: 30)
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(.white)
                                    }
                                }
                                .frame(width: 30, height: 30)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Shortcut input + live validation
                VStack(alignment: .leading, spacing: 6) {
                    Text(store.l10n.t("tag.shortcut_label"))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)

                    HStack(spacing: 8) {
                        TextField(store.l10n.t("tag.shortcut_placeholder"), text: $draftShortcut)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(.body, design: .monospaced))
                            .frame(width: 140)
                            .onChange(of: draftShortcut) { _, newValue in
                                let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                                if trimmed.count > 1, let last = trimmed.last {
                                    draftShortcut = String(last)
                                } else if trimmed != newValue {
                                    draftShortcut = trimmed
                                }
                            }

                        if !draftShortcut.isEmpty {
                            Button {
                                draftShortcut = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }

                        Spacer()
                    }

                    if let feedback = validationFeedback {
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: feedback.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(feedback.isError ? .red : .green)
                                .padding(.top, 1)
                            Text(feedback.message)
                                .font(.caption)
                                .foregroundStyle(feedback.isError ? .red : .green)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill((feedback.isError ? Color.red : Color.green).opacity(0.1))
                        )
                    } else {
                        Text(isChinese ? "留空表示不绑定快捷键。全局保留键：0–5、X、G、E、C、Z、F、?、[、]" : "Leave empty for no shortcut. Reserved global keys: 0–5, X, G, E, C, Z, F, ?, [, ]")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                // Save action
                HStack {
                    Spacer()
                    Button {
                        saveDraft()
                    } label: {
                        Text(editingTagID == nil
                             ? store.l10n.t("tag.add_new")
                             : (isChinese ? "保存修改" : "Save Changes"))
                            .frame(minWidth: 100)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canSave)
                }
                .padding(.top, 6)
            }
            .padding(18)
        }
    }

    // MARK: - Footer
    private var footerView: some View {
        HStack {
            Text(isChinese ? "共 \(store.tags.count) 个标签" : "\(store.tags.count) tags")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button(isChinese ? "完成" : "Done") {
                dismiss()
            }
            .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    // MARK: - Actions
    private func beginEditing(_ tag: PhotoTag) {
        editingTagID = tag.id
        draftName = tag.name
        draftCategory = tag.category
        draftColorHex = tag.colorHex
        draftShortcut = tag.shortcutKey ?? ""
    }

    private func resetDraft() {
        editingTagID = nil
        draftName = ""
        draftCategory = .scene
        draftColorHex = Self.colorPalette[0]
        draftShortcut = ""
    }

    private func saveDraft() {
        guard canSave else { return }
        let normalizedKey = ShortcutValidator.normalize(draftShortcut)
        if let id = editingTagID {
            let updated = PhotoTag(
                id: id,
                name: draftName,
                category: draftCategory,
                colorHex: draftColorHex,
                shortcutKey: normalizedKey
            )
            let result = store.updateTag(updated)
            if result == .valid || result == .empty {
                resetDraft()
            }
        } else {
            let result = store.addTag(
                name: draftName,
                category: draftCategory,
                colorHex: draftColorHex,
                shortcutKey: normalizedKey
            )
            if result == .valid || result == .empty {
                resetDraft()
            }
        }
    }

    private func deleteTag(_ tag: PhotoTag) {
        if editingTagID == tag.id {
            resetDraft()
        }
        store.deleteTag(tag.id)
    }
}
