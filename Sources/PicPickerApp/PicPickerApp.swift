import AppKit
import PicPickerCore
import SwiftUI

/// AppKit delegate ensuring PicPicker activates as a regular foreground macOS app
/// both when launched via `swift run` and as a bundled `.app`, loads the Dock icon,
/// and flushes pending catalog writes on quit.
@MainActor
final class PicPickerAppDelegate: NSObject, NSApplicationDelegate {
    weak var store: LibraryStore?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        if let iconURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns")
            ?? LocalizationManager.appIconURL,
           let iconImage = NSImage(contentsOf: iconURL) {
            NSApp.applicationIconImage = iconImage
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationWillTerminate(_ notification: Notification) {
        store?.persistCatalogImmediately()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct PicPickerApp: App {
    @NSApplicationDelegateAdaptor(PicPickerAppDelegate.self) private var appDelegate
    private let store = LibraryStore()

    private var preferredColorScheme: ColorScheme? {
        switch store.settings.appearance {
        case .system:
            return nil
        case .light:
            return .light
        case .dark:
            return .dark
        }
    }

    private var exportMenuTitle: String {
        store.l10n.t("menu.export")
    }

    var body: some Scene {
        WindowGroup {
            MainWorkspaceView(store: store)
                .preferredColorScheme(preferredColorScheme)
                .frame(minWidth: 960, minHeight: 620)
                .onAppear {
                    appDelegate.store = store
                }
        }
        .defaultSize(width: 1360, height: 860)
        .commands {
            // PicPicker -> Settings (Cmd+,)
            CommandGroup(replacing: .appSettings) {
                Button(store.l10n.t("toolbar.settings")) {
                    store.showSettings = true
                }
                .keyboardShortcut(",", modifiers: [.command])
            }

            // File -> Open Folder (Cmd+O) & Open Recent
            CommandGroup(replacing: .newItem) {
                Button(store.l10n.t("menu.open_folder")) {
                    if let url = FolderPickerHelper.chooseFolder() {
                        Task {
                            await store.openFolder(url)
                        }
                    }
                }
                .keyboardShortcut("o", modifiers: [.command])

                Menu(store.l10n.t("menu.open_recent")) {
                    let recentPaths = store.settings.recentFolders.filter {
                        FileManager.default.fileExists(atPath: $0)
                    }
                    if recentPaths.isEmpty {
                        Text(store.l10n.t("menu.no_recent"))
                    } else {
                        ForEach(recentPaths, id: \.self) { path in
                            let url = URL(fileURLWithPath: path)
                            Button(url.lastPathComponent) {
                                Task {
                                    await store.openFolder(url)
                                }
                            }
                        }
                        Divider()
                        Button(store.l10n.t("menu.clear_recent")) {
                            store.clearRecentFolders()
                        }
                    }
                }
            }

            // Edit -> Undo (Cmd+Z) / Redo (Cmd+Shift+Z)
            CommandGroup(replacing: .undoRedo) {
                Button("Undo") {
                    store.undo()
                }
                .keyboardShortcut("z", modifiers: [.command])
                .disabled(!store.canUndo)

                Button("Redo") {
                    store.redo()
                }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(!store.canRedo)
            }

            // Library Menu
            CommandMenu(store.l10n.t("sidebar.library")) {
                Button(store.l10n.t("menu.share")) {
                    let urls = ExportService.shareURLs(for: store.filteredPhotos)
                    NativeSharePresenter.share(urls: urls)
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(store.filteredPhotos.isEmpty)

                Button(exportMenuTitle) {
                    store.showExportSheet = true
                }
                .keyboardShortcut("e", modifiers: [.command])
                .disabled(store.filteredPhotos.isEmpty)

                Button(store.l10n.t("menu.write_metadata")) {
                    Task {
                        _ = await store.writeMetadataToOriginalFiles()
                    }
                }
                .keyboardShortcut("s", modifiers: [.command])
                .disabled(store.filteredPhotos.isEmpty)

                Button(store.l10n.t("menu.export_xmp")) {
                    Task {
                        _ = await store.exportXmpSidecarsForFiltered()
                    }
                }
                .keyboardShortcut("x", modifiers: [.command, .shift])
                .disabled(store.filteredPhotos.isEmpty)

                Divider()

                Button(store.l10n.t("menu.manage_tags")) {
                    store.showTagManager = true
                }
                .keyboardShortcut("t", modifiers: [.command])

                Button(store.l10n.t("menu.delete_rejected")) {
                    store.showDeleteRejectedSheet = true
                }
                .keyboardShortcut(.delete, modifiers: [.command, .shift])
                .disabled(store.rejectedPhotos.isEmpty)

                Divider()

                Button(store.l10n.t("menu.clear_cache")) {
                    store.clearImageCaches()
                }
            }

            // Help -> User Manual & Shortcuts (Cmd+/)
            CommandGroup(replacing: .help) {
                Button(store.l10n.t("menu.manual")) {
                    store.showHelpManual = true
                }
                .keyboardShortcut("/", modifiers: [.command])
            }
        }
    }
}
