import AppKit
import LusterCore
import SwiftUI

@MainActor
final class LusterAppDelegate: NSObject, NSApplicationDelegate {
    var onOpenURLs: (([URL]) -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if CommandLine.arguments.contains("--export-screenshots") {
            NSApp.setActivationPolicy(.accessory)
            return
        }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            for window in sender.windows where window.canBecomeMain {
                window.makeKeyAndOrderFront(nil)
            }
        }
        sender.activate(ignoringOtherApps: true)
        return true
    }

    /// Supports dragging `.app` bundles or folders directly onto the Luster Dock icon.
    func application(_ sender: NSApplication, open urls: [URL]) {
        sender.activate(ignoringOtherApps: true)
        for window in sender.windows where window.canBecomeMain {
            window.makeKeyAndOrderFront(nil)
        }
        onOpenURLs?(urls)
    }
}

@main
struct LusterApp: App {
    @NSApplicationDelegateAdaptor(LusterAppDelegate.self) private var appDelegate
    @State private var vm = LusterViewModel()

    var body: some Scene {
        Window("Luster", id: "main") {
            MainView(vm: vm)
                .frame(minWidth: 960, minHeight: 640)
                .onAppear {
                    appDelegate.onOpenURLs = { urls in
                        Task { await vm.handleDroppedURLs(urls) }
                    }
                    vm.setMainWindowVisible(true)
                    if !ScreenshotExporter.runIfRequested(vm: vm) {
                        _ = PromoRecorder.runIfRequested(vm: vm)
                    }
                }
                .onDisappear {
                    vm.setMainWindowVisible(false)
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1000, height: 700)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Studio Preferences…") {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        vm.isShowingSettings.toggle()
                    }
                }
                .keyboardShortcut(",", modifiers: .command)
            }

            CommandGroup(replacing: .undoRedo) {
                Button("Undo Last Trash") {
                    Task { await vm.undoLastTrash() }
                }
                .keyboardShortcut("z", modifiers: .command)
                .disabled(vm.bannerUndoBatch == nil)
            }

            CommandMenu("Studio") {
                Button("Command Palette…") {
                    withAnimation(.easeOut(duration: 0.16)) {
                        vm.isShowingCommandPalette.toggle()
                    }
                }
                .keyboardShortcut("k", modifiers: .command)

                Divider()

                Button("Run Smart Care Scan") {
                    vm.selectedTab = .smartCare
                    vm.isShowingSettings = false
                    Task { await vm.runSmartCareScan() }
                }
                .keyboardShortcut("r", modifiers: .command)

                Button("Scan Developer Junk") {
                    vm.selectedTab = .devJunk
                    vm.isShowingSettings = false
                    Task { await vm.runDevJunkScan() }
                }
                .keyboardShortcut("d", modifiers: [.command, .shift])

                Button("Filter Applications") {
                    vm.isShowingSettings = false
                    vm.selectedTab = .apps
                    vm.focusAppSearchTrigger += 1
                }
                .keyboardShortcut("f", modifiers: .command)

                Divider()

                Button("Space Lens Back") {
                    Task { await vm.navigateSpaceLensBack() }
                }
                .keyboardShortcut("[", modifiers: .command)
                .disabled(vm.selectedTab != .spaceLens || vm.spaceLens.backStack.isEmpty)

                Button("Space Lens Forward") {
                    Task { await vm.navigateSpaceLensForward() }
                }
                .keyboardShortcut("]", modifiers: .command)
                .disabled(vm.selectedTab != .spaceLens || vm.spaceLens.forwardStack.isEmpty)

                Button("Empty Trash…") {
                    vm.showEmptyTrashConfirmation = true
                }
                .keyboardShortcut(.delete, modifiers: [.command, .shift])
                .disabled(vm.cleanup.trashItemCount == 0)

                Divider()

                Button("Switch Paper / Blackboard") {
                    vm.prefs.toggleSurfaceMode()
                }
                .keyboardShortcut("t", modifiers: [.command, .option])

                Toggle("Translucent Surface", isOn: Bindable(vm.prefs).isTranslucentGlass)

                Button(vm.isSidebarCollapsed ? "Expand Sidebar" : "Collapse Sidebar") {
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                        vm.isSidebarCollapsed.toggle()
                    }
                }
                .keyboardShortcut("\\", modifiers: .command)

                Toggle("Completion Chimes", isOn: Bindable(vm.prefs).soundEnabled)
                    .keyboardShortcut("m", modifiers: [.command, .option])

                Divider()

                ForEach(Array(LusterTab.allCases.enumerated()), id: \.element.id) { idx, tab in
                    Button("Show \(tab.title)") {
                        vm.isShowingSettings = false
                        vm.selectedTab = tab
                    }
                    .keyboardShortcut(KeyEquivalent(Character("\(idx + 1)")), modifiers: .command)
                }
            }
        }

        MenuBarExtra {
            MenuBarPopoverView(vm: vm)
        } label: {
            HStack(spacing: 4) {
                Image(nsImage: LusterMenuBarIcon.templateImage)
                let text = vm.menuBarLabel
                if !text.isEmpty {
                    Text(text)
                        .monospacedDigit()
                }
            }
        }
        .menuBarExtraStyle(.window)
    }
}
