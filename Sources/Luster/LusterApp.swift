import AppKit
import SwiftUI

final class LusterAppDelegate: NSObject, NSApplicationDelegate {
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
}

@main
struct LusterApp: App {
    @NSApplicationDelegateAdaptor(LusterAppDelegate.self) private var appDelegate
    @State private var vm = LusterViewModel()

    var body: some Scene {
        WindowGroup("Luster", id: "main") {
            MainView(vm: vm)
                .frame(minWidth: 920, minHeight: 620)
                .onAppear {
                    _ = ScreenshotExporter.runIfRequested(vm: vm)
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 980, height: 680)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Studio Preferences…") {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        vm.isShowingSettings.toggle()
                    }
                }
                .keyboardShortcut(",", modifiers: .command)
            }

            CommandMenu("Studio") {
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

                Button("Empty Trash…") {
                    vm.showEmptyTrashConfirmation = true
                }
                .keyboardShortcut(.delete, modifiers: [.command, .shift])
                .disabled(vm.trashItemCount == 0)

                Divider()

                Toggle("Translucent Desktop Glass", isOn: $vm.isTranslucentGlass)
                    .keyboardShortcut("g", modifiers: .command)

                Toggle("Completion Chimes", isOn: $vm.soundEnabled)
                    .keyboardShortcut("m", modifiers: .command)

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
                Image(systemName: "sparkles")
                Text(vm.menuBarLabel)
                    .monospacedDigit()
            }
        }
        .menuBarExtraStyle(.window)
    }
}
