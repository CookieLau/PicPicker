import AppKit
import PicPickerCore
import SwiftUI
import UniformTypeIdentifiers

/// Primary application workspace hosting the Welcome screen, 3-pane darkroom layout,
/// top toolbar, bottom status bar, floating HUD, modal sheets, and keyboard monitor.
public struct MainWorkspaceView: View {
    @Bindable public var store: LibraryStore

    @State private var keyHandler = KeyEventHandler()
    @State private var isDropTargeted = false

    public init(store: LibraryStore) {
        self.store = store
    }

    private var l10n: LocalizationManager { store.l10n }

    public var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                if store.currentFolderURL == nil {
                    welcomeScreen
                } else {
                    workspaceContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
                handleFolderDrop(providers: providers)
            }

            if let hud = store.hudMessage {
                hudOverlay(hud)
                    .padding(.bottom, store.currentFolderURL == nil ? 28 : 44)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(20)
            }
        }
        .animation(.easeOut(duration: 0.18), value: store.hudMessage?.id)
        .background(Color(nsColor: .windowBackgroundColor))
        .navigationTitle(l10n.t("app.name"))
        .toolbar {
            if store.currentFolderURL != nil {
                workspaceToolbar
            }
        }
        .sheet(isPresented: $store.showTagManager) {
            TagManagerSheet(store: store)
        }
        .sheet(isPresented: $store.showDeleteRejectedSheet) {
            DeleteRejectedSheet(store: store)
        }
        .sheet(isPresented: $store.showExportSheet) {
            ExportSheet(store: store)
        }
        .sheet(isPresented: $store.showHelpManual) {
            HelpManualView(store: store)
        }
        .sheet(isPresented: $store.showSettings) {
            SettingsView(store: store)
        }
        .alert(
            l10n.t("app.name"),
            isPresented: Binding(
                get: { store.errorMessage != nil },
                set: { if !$0 { store.errorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {
                store.errorMessage = nil
            }
        } message: {
            Text(store.errorMessage ?? "")
        }
        .onAppear {
            keyHandler.install(store: store)
        }
        .onDisappear {
            keyHandler.uninstall()
        }
        .task {
            while !Task.isCancelled {
                store.refreshMemoryFootprint()
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    private var exportToolbarLabel: String {
        let key = "toolbar.export"
        let resolved = l10n.t(key)
        if resolved != key {
            return resolved
        }
        return l10n.effectiveLanguageCode == "zh-Hans" ? "导出筛选结果" : "Export Picks"
    }

    // MARK: - Welcome Screen

    @ViewBuilder
    private var welcomeAppIcon: some View {
        if let iconURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns")
            ?? LocalizationManager.appIconURL,
           let nsIcon = NSImage(contentsOf: iconURL) {
            Image(nsImage: nsIcon)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: 96, height: 96)
        } else {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color.accentColor.opacity(0.22), Color(hex: "#5E5CE6").opacity(0.14)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 76, height: 76)

                Image(systemName: "camera.aperture")
                    .font(.system(size: 36, weight: .light))
                    .foregroundStyle(Color.accentColor)
            }
        }
    }

    private var welcomeScreen: some View {
        ScrollView {
            VStack(spacing: 28) {
                // Hero & Drop Zone
                VStack(spacing: 16) {
                    welcomeAppIcon

                    VStack(spacing: 6) {
                        Text(l10n.t("welcome.title"))
                            .font(.system(size: 28, weight: .bold))
                        Text(l10n.t("welcome.subtitle"))
                            .font(.system(size: 14))
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        openFolderPanel()
                    } label: {
                        Label(l10n.t("welcome.open_folder"), systemImage: "folder.badge.plus")
                            .font(.system(size: 14, weight: .semibold))
                            .padding(.horizontal, 18)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .padding(.top, 4)

                    HStack(spacing: 8) {
                        Image(systemName: "arrow.down.doc")
                            .font(.system(size: 12))
                        Text(l10n.t("welcome.drop_hint"))
                            .font(.system(size: 12))
                    }
                    .foregroundStyle(isDropTargeted ? Color.accentColor : .secondary)
                    .padding(.top, 2)
                }
                .padding(.vertical, 32)
                .padding(.horizontal, 40)
                .frame(maxWidth: 620)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(isDropTargeted ? Color.accentColor.opacity(0.08) : Color(nsColor: .controlBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(
                            isDropTargeted ? Color.accentColor : Color.primary.opacity(0.12),
                            style: StrokeStyle(lineWidth: isDropTargeted ? 2 : 1, dash: isDropTargeted ? [6, 4] : [])
                        )
                )

                // Recent Folders
                if !store.settings.recentFolders.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(l10n.t("welcome.recent_folders"))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .textCase(.uppercase)
                            .tracking(0.5)

                        VStack(spacing: 4) {
                            ForEach(store.settings.recentFolders, id: \.self) { path in
                                let url = URL(fileURLWithPath: path)
                                Button {
                                    Task { await store.openFolder(url) }
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: "folder.fill")
                                            .font(.system(size: 14))
                                            .foregroundStyle(Color.accentColor)

                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(url.lastPathComponent)
                                                .font(.system(size: 13, weight: .medium))
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                            Text(abbreviatedPath(path))
                                                .font(.system(size: 11))
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                                .truncationMode(.middle)
                                        }

                                        Spacer()

                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(.tertiary)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(Color(nsColor: .controlBackgroundColor))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
                                    )
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .frame(maxWidth: 620, alignment: .leading)
                }

                // Quick Culling Tips
                VStack(alignment: .leading, spacing: 10) {
                    Text(l10n.t("welcome.quick_tips_title"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)
                        .tracking(0.5)

                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: 10),
                            GridItem(.flexible(), spacing: 10)
                        ],
                        spacing: 10
                    ) {
                        quickTipCard(key: "1–5 / 0", text: l10n.t("shortcut.global.rate"))
                        quickTipCard(key: "X / ⌫", text: l10n.t("shortcut.global.reject"))
                        quickTipCard(key: "G / E / C", text: l10n.t("shortcut.global.toggle_view"))
                        quickTipCard(key: "Z / ?", text: l10n.t("shortcut.global.zoom"))
                        quickTipCard(key: "⌘S", text: l10n.t("menu.write_metadata"))
                        quickTipCard(key: "⌘E", text: l10n.t("menu.export"))
                    }
                }
                .frame(maxWidth: 620, alignment: .leading)
            }
            .padding(40)
            .frame(maxWidth: .infinity)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func quickTipCard(key: String, text: String) -> some View {
        HStack(spacing: 10) {
            Text(key)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(.primary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color.primary.opacity(0.08))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.75)
                )

            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
        )
    }

    // MARK: - Main 3-Pane Workspace

    private var workspaceContent: some View {
        VStack(spacing: 0) {
            HSplitView {
                SidebarView(store: store)
                    .frame(minWidth: 220, idealWidth: 250, maxWidth: 320)

                centerStage
                    .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)

                if store.showInspector {
                    InspectorView(store: store)
                        .frame(minWidth: 240, idealWidth: 270, maxWidth: 340)
                }
            }

            Divider()
                .opacity(0.35)

            statusBar
        }
    }

    private var centerStage: some View {
        ZStack {
            switch store.viewMode {
            case .grid:
                GridBrowserView(store: store)
            case .loupe:
                LoupeView(store: store)
            case .compare:
                CompareView(store: store)
            }

            if store.isScanning {
                VStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.regular)
                    Text(l10n.t("status.scanning"))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 18)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .background(Color(nsColor: .underPageBackgroundColor))
    }

    // MARK: - Top Toolbar

    @ToolbarContentBuilder
    private var workspaceToolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            Menu {
                Button {
                    openFolderPanel()
                } label: {
                    Label(l10n.t("menu.open_folder"), systemImage: "folder.badge.plus")
                }

                let recentPaths = store.settings.recentFolders.filter {
                    FileManager.default.fileExists(atPath: $0)
                }
                if !recentPaths.isEmpty {
                    Divider()
                    Section(l10n.t("menu.open_recent")) {
                        ForEach(recentPaths, id: \.self) { path in
                            let url = URL(fileURLWithPath: path)
                            Button {
                                Task {
                                    await store.openFolder(url)
                                }
                            } label: {
                                Label(url.lastPathComponent, systemImage: "folder")
                            }
                        }
                    }
                    Divider()
                    Button(l10n.t("menu.clear_recent"), role: .destructive) {
                        store.clearRecentFolders()
                    }
                }
            } label: {
                Label(l10n.t("toolbar.open_folder"), systemImage: "folder")
            } primaryAction: {
                openFolderPanel()
            }
            .help(l10n.t("toolbar.open_folder"))
        }

        ToolbarItem(placement: .principal) {
            Picker("", selection: viewModeBinding) {
                Label(l10n.t("toolbar.grid"), systemImage: "square.grid.2x2")
                    .tag(ViewMode.grid)
                Label(l10n.t("toolbar.loupe"), systemImage: "photo")
                    .tag(ViewMode.loupe)
                Label(l10n.t("toolbar.compare"), systemImage: "rectangle.split.2x1")
                    .tag(ViewMode.compare)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 240)
        }

        ToolbarItemGroup(placement: .primaryAction) {
            // Sort picker
            Menu {
                Picker(l10n.t("toolbar.sort"), selection: $store.filter.sortOption) {
                    Text(l10n.t("sort.file_name")).tag(SortOption.fileName)
                    Text(l10n.t("sort.date_modified")).tag(SortOption.dateModified)
                    Text(l10n.t("sort.rating_desc")).tag(SortOption.ratingDescending)
                    Text(l10n.t("sort.file_size_desc")).tag(SortOption.fileSizeDescending)
                }
            } label: {
                Label(l10n.t("toolbar.sort"), systemImage: "arrow.up.arrow.down")
            }
            .help(l10n.t("toolbar.sort"))

            // Sort direction toggle
            Button {
                store.filter.sortAscending.toggle()
            } label: {
                Image(systemName: store.filter.sortAscending ? "arrow.up" : "arrow.down")
            }
            .help(store.filter.sortAscending ? l10n.t("sort.ascending") : l10n.t("sort.descending"))

            if store.filter.isActive {
                Button {
                    store.filter.reset()
                } label: {
                    Label(l10n.t("toolbar.clear_filters"), systemImage: "line.3.horizontal.decrease.circle.fill")
                }
                .help(l10n.t("toolbar.clear_filters"))
            }

            // Native macOS Share (AirDrop, Messages, Mail, Photos…) for filtered picks
            NativeShareButton {
                ExportService.shareURLs(for: store.filteredPhotos)
            } label: {
                Label(l10n.t("toolbar.share"), systemImage: "square.and.arrow.up")
            }
            .disabled(store.filteredPhotos.isEmpty)
            .help(l10n.t("toolbar.share"))

            // Export Filtered Picks to folder
            Button {
                store.showExportSheet = true
            } label: {
                Label(exportToolbarLabel, systemImage: "folder.badge.plus")
            }
            .disabled(store.filteredPhotos.isEmpty)
            .help(exportToolbarLabel)

            // Delete Rejected with red badge
            Button {
                store.showDeleteRejectedSheet = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "trash")
                        .foregroundStyle(store.rejectedPhotos.isEmpty ? Color.secondary : Color(hex: "#FF453A"))
                    if !store.rejectedPhotos.isEmpty {
                        Text("\(store.rejectedPhotos.count)")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color(hex: "#FF453A")))
                    }
                }
            }
            .disabled(store.rejectedPhotos.isEmpty)
            .help(l10n.t("toolbar.delete_rejected"))

            // Inspector toggle
            Button {
                store.showInspector.toggle()
            } label: {
                Label(l10n.t("toolbar.inspector"), systemImage: "sidebar.right")
            }
            .help(l10n.t("toolbar.inspector"))

            // Help Manual
            Button {
                store.showHelpManual = true
            } label: {
                Label(l10n.t("toolbar.help"), systemImage: "questionmark.circle")
            }
            .help(l10n.t("toolbar.help"))

            // Settings
            Button {
                store.showSettings = true
            } label: {
                Label(l10n.t("toolbar.settings"), systemImage: "gearshape")
            }
            .help(l10n.t("toolbar.settings"))
        }
    }

    private var viewModeBinding: Binding<ViewMode> {
        Binding(
            get: { store.viewMode },
            set: { newMode in
                if newMode == .compare {
                    store.enterCompareMode()
                } else {
                    store.viewMode = newMode
                }
            }
        )
    }

    // MARK: - Bottom Status Bar

    private var statusBar: some View {
        HStack(spacing: 14) {
            Text(l10n.t("status.showing_count", store.filteredPhotos.count, store.allPhotos.count))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)

            if let idx = store.selectedFilteredIndex {
                Text(l10n.t("status.selected_index", idx + 1))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            if !store.rejectedPhotos.isEmpty {
                Text(l10n.t("status.rejected_count", store.rejectedPhotos.count))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color(hex: "#FF453A"))
            }

            Spacer()

            if store.viewMode == .grid {
                HStack(spacing: 6) {
                    Image(systemName: "photo")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)

                    Slider(
                        value: Binding(
                            get: { store.settings.thumbnailSize },
                            set: { newValue in
                                store.updateSettings { $0.thumbnailSize = newValue }
                            }
                        ),
                        in: 110...320
                    )
                    .controlSize(.mini)
                    .frame(width: 110)

                    Image(systemName: "photo")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
            }

            if store.settings.showMemoryInStatusBar && !store.memoryFootprintText.isEmpty {
                Divider()
                    .frame(height: 12)
                    .opacity(0.4)

                Text(l10n.t("status.memory_usage", store.memoryFootprintText))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 28)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Floating HUD Toast

    private func hudOverlay(_ hud: HUDMessage) -> some View {
        HStack(spacing: 8) {
            Image(systemName: hud.icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(hud.accentHex.map { Color(hex: $0) } ?? .primary)

            Text(hud.text)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background(
            Capsule(style: .continuous)
                .fill(.regularMaterial)
                .shadow(color: .black.opacity(0.22), radius: 10, y: 4)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75)
        )
        .allowsHitTesting(false)
    }

    // MARK: - Helpers

    private func openFolderPanel() {
        guard let url = FolderPickerHelper.chooseFolder() else { return }
        Task {
            await store.openFolder(url)
        }
    }

    private func handleFolderDrop(providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) else {
            return false
        }

        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            let droppedURL: URL?
            if let data = item as? Data {
                droppedURL = URL(dataRepresentation: data, relativeTo: nil)
            } else if let url = item as? URL {
                droppedURL = url
            } else {
                droppedURL = nil
            }

            guard let url = droppedURL else { return }
            var isDir: ObjCBool = false
            let exists = FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
            guard exists else { return }
            let targetFolder = isDir.boolValue ? url : url.deletingLastPathComponent()

            Task { @MainActor in
                await store.openFolder(targetFolder)
            }
        }
        return true
    }

    private func abbreviatedPath(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path.hasPrefix(home) {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }
}
