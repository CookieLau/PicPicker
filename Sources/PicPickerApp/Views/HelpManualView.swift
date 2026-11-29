import SwiftUI
import PicPickerCore

public struct HelpManualView: View {
    @Bindable var store: LibraryStore
    @Environment(\.dismiss) private var dismiss

    private enum ManualTab: String, CaseIterable, Identifiable {
        case workflow
        case shortcuts
        case filtering
        case performance

        var id: String { rawValue }

        var titleKey: String {
            switch self {
            case .workflow: return "manual.tab.workflow"
            case .shortcuts: return "manual.tab.shortcuts"
            case .filtering: return "manual.tab.filtering"
            case .performance: return "manual.tab.performance"
            }
        }

        var iconName: String {
            switch self {
            case .workflow: return "list.number"
            case .shortcuts: return "keyboard"
            case .filtering: return "line.3.horizontal.decrease.circle"
            case .performance: return "memorychip"
            }
        }
    }

    @State private var selectedTab: ManualTab = .workflow

    public init(store: LibraryStore) {
        self.store = store
    }

    private var isChinese: Bool {
        store.l10n.effectiveLanguageCode == "zh-Hans"
    }

    public var body: some View {
        VStack(spacing: 0) {
            headerView
            Divider()
            tabBar
            Divider()

            ScrollView {
                Group {
                    switch selectedTab {
                    case .workflow:
                        workflowContent
                    case .shortcuts:
                        shortcutsContent
                    case .filtering:
                        filteringContent
                    case .performance:
                        performanceContent
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider()
            footerView
        }
        .frame(width: 700, height: 560)
        .onAppear {
            store.refreshMemoryFootprint()
        }
    }

    // MARK: - Header & Tabs
    private var headerView: some View {
        HStack(spacing: 12) {
            Image(systemName: "book.pages.fill")
                .font(.system(size: 24))
                .foregroundStyle(.tint)

            VStack(alignment: .leading, spacing: 2) {
                Text(store.l10n.t("manual.title"))
                    .font(.headline)
                Text(store.l10n.t("welcome.subtitle"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private var tabBar: some View {
        HStack(spacing: 6) {
            ForEach(ManualTab.allCases) { tab in
                let isSelected = selectedTab == tab
                Button {
                    selectedTab = tab
                } label: {
                    Label(store.l10n.t(tab.titleKey), systemImage: tab.iconName)
                        .font(.subheadline.weight(isSelected ? .semibold : .regular))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(isSelected ? Color.accentColor.opacity(0.16) : Color.clear)
                        )
                        .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.5))
    }

    // MARK: - Tab 1: Workflow
    private var workflowContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(store.l10n.t("manual.workflow.intro"))
                .font(.callout)
                .foregroundStyle(.secondary)

            workflowStepCard(
                step: 1,
                icon: "folder.badge.plus",
                tint: .blue,
                title: store.l10n.t("manual.workflow.step1.title"),
                description: store.l10n.t("manual.workflow.step1.body"),
                keys: ["⌘O"]
            )

            workflowStepCard(
                step: 2,
                icon: "star.leadinghalf.filled",
                tint: .orange,
                title: store.l10n.t("manual.workflow.step2.title"),
                description: store.l10n.t("manual.workflow.step2.body"),
                keys: ["X", "1", "0", "←", "→"]
            )

            workflowStepCard(
                step: 3,
                icon: "arrow.up.circle.fill",
                tint: .purple,
                title: store.l10n.t("manual.workflow.step3.title"),
                description: store.l10n.t("manual.workflow.step3.body"),
                keys: ["]", "[", "2", "3", "5", "C", "Z"]
            )

            workflowStepCard(
                step: 4,
                icon: "trash.circle.fill",
                tint: .red,
                title: store.l10n.t("manual.workflow.step4.title"),
                description: store.l10n.t("manual.workflow.step4.body"),
                keys: ["L", "P", "A", "S"]
            )
        }
    }

    private func workflowStepCard(
        step: Int,
        icon: String,
        tint: Color,
        title: String,
        description: String,
        keys: [String]
    ) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(tint.opacity(0.15))
                    .frame(width: 40, height: 40)
                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundStyle(tint)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(description)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 6) {
                    ForEach(keys, id: \.self) { key in
                        keycap(key)
                    }
                }
                .padding(.top, 2)
            }

            Spacer(minLength: 0)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.65))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
        )
    }

    // MARK: - Tab 2: Shortcuts
    private var shortcutsContent: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Global shortcuts table
            VStack(alignment: .leading, spacing: 10) {
                Text(store.l10n.t("manual.shortcuts.global_section"))
                    .font(.headline)

                VStack(spacing: 0) {
                    ForEach(Array(globalShortcuts.enumerated()), id: \.offset) { index, item in
                        HStack {
                            HStack(spacing: 4) {
                                ForEach(item.keys, id: \.self) { k in
                                    keycap(k)
                                }
                            }
                            .frame(width: 130, alignment: .leading)

                            Text(item.description)
                                .font(.callout)

                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(index.isMultiple(of: 2) ? Color.primary.opacity(0.03) : Color.clear)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
            }

            // Dynamic custom tag shortcuts read live from store.tags
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(store.l10n.t("manual.shortcuts.custom_section"))
                        .font(.headline)
                    Spacer()
                    Button(store.l10n.t("sidebar.manage_tags")) {
                        dismiss()
                        store.showTagManager = true
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                if store.tags.isEmpty {
                    Text(isChinese ? "尚未配置自定义标签" : "No custom tags configured yet")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(12)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(store.tags.enumerated()), id: \.element.id) { index, tag in
                            HStack(spacing: 10) {
                                Group {
                                    if let key = tag.shortcutKey, !key.isEmpty {
                                        keycap(key.uppercased())
                                    } else {
                                        Text(store.l10n.t("tag.no_shortcut"))
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                    }
                                }
                                .frame(width: 70, alignment: .leading)

                                Circle()
                                    .fill(Color(hex: tag.colorHex))
                                    .frame(width: 10, height: 10)

                                Text(tag.name)
                                    .font(.callout.weight(.medium))

                                Spacer()

                                Text(store.l10n.t(tag.category.localizationKey))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2)
                                    .background(
                                        Capsule().fill(Color.primary.opacity(0.06))
                                    )
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(index.isMultiple(of: 2) ? Color.primary.opacity(0.03) : Color.clear)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                    )
                }
            }
        }
    }

    private var globalShortcuts: [(keys: [String], description: String)] {
        [
            (["1–5"], store.l10n.t("shortcut.global.rate") + (isChinese ? "（重复按清除）" : " (Press again to clear)")),
            (["0"], store.l10n.t("shortcut.global.clear_rating")),
            (["X"], store.l10n.t("shortcut.global.reject")),
            (["]"], store.l10n.t("shortcut.global.promote")),
            (["["], store.l10n.t("shortcut.global.demote")),
            (["G"], store.l10n.t("shortcut.global.grid")),
            (["E"], store.l10n.t("shortcut.global.loupe")),
            (["C"], store.l10n.t("shortcut.global.compare")),
            (["Z"], store.l10n.t("shortcut.global.zoom")),
            (["←", "→"], isChinese ? "上一张 / 下一张照片" : "Previous / Next Photo"),
            (["?"], store.l10n.t("shortcut.global.help")),
            (["⌘Z"], isChinese ? "撤销上一步操作" : "Undo Last Action"),
            (["⇧⌘Z"], isChinese ? "重做操作" : "Redo Action")
        ]
    }

    // MARK: - Tab 3: Filtering & Tagging
    private var filteringContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(store.l10n.t("manual.filtering.body"))
                .font(.callout)
                .foregroundStyle(.secondary)

            infoCard(
                icon: "star.fill",
                tint: .orange,
                title: isChinese ? "星级多轮晋级筛选" : "Multi-Pass Star Rating Filters",
                bodyText: isChinese
                    ? "初筛时给候选片打 1★，第二轮在左侧边栏勾选“1★ 及以上”仅浏览候选集，使用 ] 键或 2/3/5 键逐步晋级精选片，专注力零干扰。"
                    : "Rate candidates 1★ in Pass 1, then filter by \"1★ & Up\" in the sidebar for Pass 2–3. Promote keepers to 2★, 3★, or 5★ with ] or 2/3/5 without seeing rejected clutter."
            )

            infoCard(
                icon: "tag.fill",
                tint: .blue,
                title: isChinese ? "多标签“全部匹配 / 任一匹配”" : "Multi-Tag AND / OR Matching",
                bodyText: isChinese
                    ? "在左侧标签筛选区可同时点选多个标签，切换“全部匹配 (AND)”精准查找同时满足场景与人物的照片（例如：夜景 + 人物 A），或切换“任一匹配 (OR)”合并浏览多个主题。"
                    : "Select multiple tags in the sidebar and toggle between Match All (AND) to pinpoint exact intersections (e.g., Night + Person A) or Match Any (OR) to combine related themes."
            )

            infoCard(
                icon: "keyboard.badge.ellipsis",
                tint: .purple,
                title: isChinese ? "自定义单键标签快捷键" : "Custom Single-Key Tag Shortcuts",
                bodyText: isChinese
                    ? "在“标签管理”中可自由增删场景、人物或自定义标签，并绑定任意未被全局占用的 A–Z 单键快捷键。系统会实时检测冲突并提示。"
                    : "Open Tag Manager to create or edit Scene, Person, and Custom tags with any available A–Z single-key shortcut. Built-in live validation prevents conflicts with global keys."
            )
        }
    }

    // MARK: - Tab 4: Performance & Memory
    private var performanceContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Live memory readout card
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.green.opacity(0.14))
                        .frame(width: 44, height: 44)
                    Image(systemName: "gauge.with.dots.needle.33percent")
                        .font(.system(size: 20))
                        .foregroundStyle(.green)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(isChinese ? "当前实时内存占用" : "Current Live Memory Footprint")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(store.memoryFootprintText.isEmpty ? "—" : store.memoryFootprintText)
                        .font(.title3.weight(.semibold).monospacedDigit())
                }

                Spacer()

                Button {
                    store.refreshMemoryFootprint()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button(store.l10n.t("settings.clear_cache")) {
                    store.clearImageCaches()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor).opacity(0.7))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.green.opacity(0.25), lineWidth: 1)
            )

            Text(store.l10n.t("manual.performance.body"))
                .font(.callout)
                .foregroundStyle(.secondary)

            infoCard(
                icon: "photo.on.rectangle.angled",
                tint: .cyan,
                title: isChinese ? "ImageIO 按需降采样解码" : "On-Demand ImageIO Downsampling",
                bodyText: isChinese
                    ? "缩略图与大图预览均通过 CGImageSource 直接按目标像素尺寸解码，绝不将数千万像素的 RAW 全尺寸位图常驻内存。"
                    : "Thumbnails and loupe previews are decoded directly to target pixel bounds via ImageIO, avoiding full-resolution RAW bitmap allocations."
            )

            infoCard(
                icon: "internaldrive",
                tint: .indigo,
                title: isChinese ? "有界双层缓存（缩略图 / 预览图）" : "Bounded Dual-Tier Caches",
                bodyText: isChinese
                    ? "缩略图与大图预览缓存均设置严格字节预算上限（可在“设置”中调整），超出上限时自动淘汰旧条目，并在切换文件夹时立即清空。"
                    : "Thumbnail and preview caches enforce strict byte budgets configurable in Settings, automatically evicting older entries and clearing immediately when switching folders."
            )

            infoCard(
                icon: "doc.text.magnifyingglass",
                tint: .teal,
                title: isChinese ? "惰性 EXIF 读取" : "Lazy EXIF Extraction",
                bodyText: isChinese
                    ? "扫描文件夹时仅索引基础文件元数据，仅在您选中某张照片时才异步读取其 EXIF 拍摄参数，实现千张照片秒级打开。"
                    : "Folder scanning indexes only lightweight file attributes; EXIF metadata is loaded asynchronously on demand for the currently selected photo."
            )
        }
    }

    // MARK: - Helpers
    private func infoCard(icon: String, tint: Color, title: String, bodyText: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundStyle(tint)
                .frame(width: 24, height: 24)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(bodyText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.6))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
        )
    }

    private func keycap(_ label: String) -> some View {
        Text(label)
            .font(.system(size: 11, weight: .semibold, design: .monospaced))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.primary.opacity(0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.2), lineWidth: 0.75)
            )
    }

    private var footerView: some View {
        HStack {
            Text(store.l10n.t("settings.memory_tip"))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer()
            Button(isChinese ? "关闭" : "Close") {
                dismiss()
            }
            .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }
}
