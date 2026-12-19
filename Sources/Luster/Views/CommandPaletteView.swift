import LusterCore
import SwiftUI

/// Keyboard-driven Command Palette (`⌘K`) in tactile Paper & Blackboard style.
struct CommandPaletteView: View {
    let vm: LusterViewModel
    let palette: StudioPalette
    let onDismiss: () -> Void

    @State private var query: String = ""
    @State private var selectedIndex: Int = 0
    @FocusState private var isQueryFocused: Bool

    private struct PaletteCommand: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let icon: String
        let category: String
        let shortcut: String?
        let action: @MainActor () -> Void
    }

    private var allCommands: [PaletteCommand] {
        var cmds: [PaletteCommand] = [
            PaletteCommand(id: "nav-smart", title: "Go to Smart Care", subtitle: "System hygiene & caches", icon: "sparkles", category: "Navigate", shortcut: "⌘1") {
                vm.isShowingSettings = false; vm.selectedTab = .smartCare
            },
            PaletteCommand(id: "nav-lens", title: "Go to Space Lens", subtitle: "Architectural spatial folder treemap", icon: "chart.pie", category: "Navigate", shortcut: "⌘2") {
                vm.isShowingSettings = false; vm.selectedTab = .spaceLens; vm.spaceLens.displayMode = .treemap
            },
            PaletteCommand(id: "nav-lens-hd", title: "Space Lens: Scan Macintosh HD (/)", subtitle: "Map full SSD (/Users, /Applications, /Library, /opt, /System)", icon: "internaldrive", category: "Space Lens", shortcut: nil) {
                vm.isShowingSettings = false; vm.selectedTab = .spaceLens; vm.spaceLens.displayMode = .treemap
                Task { await vm.scanSpaceLens(at: URL(fileURLWithPath: "/", isDirectory: true), pushStack: true) }
            },
            PaletteCommand(id: "nav-lens-home", title: "Space Lens: Scan Home (~)", subtitle: "Map your user home directory", icon: "house", category: "Space Lens", shortcut: nil) {
                vm.isShowingSettings = false; vm.selectedTab = .spaceLens; vm.spaceLens.displayMode = .treemap
                Task { await vm.scanSpaceLens(at: FileManager.default.homeDirectoryForCurrentUser, pushStack: true) }
            },
            PaletteCommand(id: "nav-list", title: "Open Space Lens List View", subtitle: "Proportional ruled folder breakdown", icon: "list.bullet", category: "Space Lens", shortcut: nil) {
                vm.isShowingSettings = false; vm.selectedTab = .spaceLens; vm.spaceLens.displayMode = .list
            },
            PaletteCommand(id: "nav-dups", title: "Find Exact Duplicate Files", subtitle: "SHA-256 duplicate finder", icon: "doc.on.doc", category: "Space Lens", shortcut: nil) {
                vm.isShowingSettings = false; vm.selectedTab = .spaceLens; vm.spaceLens.displayMode = .duplicates
                if !vm.spaceLens.hasScannedDuplicates { Task { await vm.spaceLens.scanDuplicates() } }
            },
            PaletteCommand(id: "nav-dev", title: "Go to Developer Junk", subtitle: "Docker, Local LLMs, Xcode & build caches", icon: "hammer", category: "Navigate", shortcut: "⌘3") {
                vm.isShowingSettings = false; vm.selectedTab = .devJunk
            },
            PaletteCommand(id: "nav-apps", title: "Go to Apps & Launch Agents", subtitle: "Uninstall apps, leftovers & login agents", icon: "square.grid.2x2", category: "Navigate", shortcut: "⌘4") {
                vm.isShowingSettings = false; vm.selectedTab = .apps
            },
            PaletteCommand(id: "nav-monitor", title: "Go to Live Monitor", subtitle: "CPU, Memory, Active Ports, Network, Disk I/O & Maintenance", icon: "gauge.with.dots.needle.67percent", category: "Navigate", shortcut: "⌘5") {
                vm.isShowingSettings = false; vm.selectedTab = .monitor
            },
            PaletteCommand(id: "nav-ports", title: "Inspect Active Listening Ports", subtitle: "Live local TCP sockets, localhost/LAN bindings & quick stop", icon: "network", category: "Monitor", shortcut: nil) {
                vm.isShowingSettings = false; vm.selectedTab = .monitor
                Task { await vm.telemetry.selectMonitorLedgerTab(.ports) }
            },
            PaletteCommand(id: "act-scan-smart", title: "Run Smart Care Scan", subtitle: "Inspect caches, logs, previews & Trash", icon: "arrow.clockwise", category: "Actions", shortcut: "⌘R") {
                vm.isShowingSettings = false; vm.selectedTab = .smartCare
                Task { await vm.runSmartCareScan() }
            },
            PaletteCommand(id: "act-scan-dev", title: "Scan Developer Junk", subtitle: "Inspect Docker, Local LLMs, Xcode, Homebrew & repos", icon: "hammer.fill", category: "Actions", shortcut: "⇧⌘D") {
                vm.isShowingSettings = false; vm.selectedTab = .devJunk
                Task { await vm.runDevJunkScan() }
            },
            PaletteCommand(id: "act-prune-llm", title: "Prune Dead Local LLM Files", subtitle: "Remove orphaned Ollama blobs & incomplete downloads", icon: "brain.head.profile", category: "Dev Tools", shortcut: nil) {
                vm.isShowingSettings = false; vm.selectedTab = .devJunk
                Task { await vm.pruneDeadLLMFiles() }
            },
            PaletteCommand(id: "act-stale-dev", title: "Select Idle Project Builds (>30d)", subtitle: "Mark untouched project artifacts older than 30 days", icon: "clock.badge.checkmark", category: "Dev Tools", shortcut: nil) {
                vm.isShowingSettings = false; vm.selectedTab = .devJunk
                vm.selectStaleProjects(olderThanDays: 30)
            },
            PaletteCommand(id: "act-trash", title: "Empty Trash…", subtitle: "Permanently delete items waiting in ~/.Trash", icon: "trash", category: "Actions", shortcut: "⇧⌘⌫") {
                vm.showEmptyTrashConfirmation = true
            }
        ]

        if vm.bannerUndoBatch != nil {
            cmds.insert(
                PaletteCommand(id: "act-undo", title: "Undo Last Trash", subtitle: "Restore recently trashed items to original paths", icon: "arrow.uturn.backward", category: "Actions", shortcut: "⌘Z") {
                    Task { await vm.undoLastTrash() }
                },
                at: 0
            )
        }

        for tool in DevToolchainActionKind.allCases {
            cmds.append(
                PaletteCommand(id: "tool-\(tool.rawValue)", title: tool.title, subtitle: tool.subtitle, icon: tool.icon, category: "Dev Tools", shortcut: nil) {
                    vm.isShowingSettings = false; vm.selectedTab = .devJunk
                    Task { await vm.runToolchainAction(tool) }
                }
            )
        }

        for task in MaintenanceTaskKind.allCases {
            cmds.append(
                PaletteCommand(id: "maint-\(task.rawValue)", title: task.title, subtitle: task.subtitle, icon: task.icon, category: "Maintenance", shortcut: nil) {
                    vm.isShowingSettings = false; vm.selectedTab = .monitor
                    Task { await vm.runMaintenance(task) }
                }
            )
        }

        for mode in LusterSurfaceMode.allCases {
            cmds.append(
                PaletteCommand(id: "surface-\(mode.rawValue)", title: "Surface: \(mode.title)", subtitle: mode.subtitle, icon: mode.icon, category: "Surface", shortcut: mode == .blackboard || mode == .paper ? "⌥⌘T" : nil) {
                    vm.prefs.surfaceMode = mode
                }
            )
        }
        cmds.append(
            PaletteCommand(id: "surface-translucent", title: vm.prefs.isTranslucentGlass ? "Disable Translucent Surface" : "Enable Translucent Surface", subtitle: "Toggle frosted behind-window wallpaper vibrancy", icon: "rectangle.on.rectangle.angled", category: "Surface", shortcut: nil) {
                vm.prefs.isTranslucentGlass.toggle()
            }
        )

        cmds.append(
            PaletteCommand(id: "surface-motion", title: vm.prefs.subtleMotionEnabled ? "Disable Subtle Studio Motion" : "Enable Subtle Studio Motion", subtitle: "Orbital scan loaders, hairline border beams & rolling counters", icon: "sparkles.rectangle.stack", category: "Surface", shortcut: nil) {
                vm.prefs.subtleMotionEnabled.toggle()
            }
        )
        cmds.append(
            PaletteCommand(id: "pref-sidebar", title: vm.isSidebarCollapsed ? "Expand Sidebar" : "Collapse Sidebar", subtitle: "Switch between full rail and compact icon bar", icon: "sidebar.left", category: "Studio", shortcut: "⌘\\") {
                withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                    vm.isSidebarCollapsed.toggle()
                }
            }
        )
        cmds.append(
            PaletteCommand(id: "pref-onboarding", title: "Replay Welcome Onboarding", subtitle: "Preview fresh-install surface, Full Disk Access & safety walkthrough", icon: "hand.wave", category: "Studio", shortcut: nil) {
                vm.replayOnboarding()
            }
        )
        cmds.append(
            PaletteCommand(id: "pref-open", title: "Open Preferences", subtitle: "Studio surface, Menu Bar readout, project roots & exclusions", icon: "slider.horizontal.3", category: "Studio", shortcut: "⌘,") {
                vm.isShowingSettings = true
            }
        )
        cmds.append(
            PaletteCommand(id: "pref-chime", title: "Toggle Completion Chimes", subtitle: "Synthesized glass chords after scans & cleanups", icon: "speaker.wave.2", category: "Studio", shortcut: "⌥⌘M") {
                vm.prefs.soundEnabled.toggle()
            }
        )

        return cmds
    }

    private var filteredCommands: [PaletteCommand] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return allCommands }
        return allCommands.filter {
            $0.title.localizedCaseInsensitiveContains(q)
                || $0.subtitle.localizedCaseInsensitiveContains(q)
                || $0.category.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        ZStack {
            Color.black.opacity(palette.isDark ? 0.56 : 0.24)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(palette.inkSecondary)
                    TextField("Search commands, scans, Docker, LLMs, or surface…", text: $query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13.5))
                        .foregroundStyle(palette.inkPrimary)
                        .focused($isQueryFocused)
                        .onSubmit { executeSelected() }

                    Text("ESC")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.inkTertiary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(palette.hairlineStrong, lineWidth: 0.8))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 13)

                Rectangle().fill(palette.hairline).frame(height: 1)

                let list = filteredCommands
                if list.isEmpty {
                    Text("No matching commands")
                        .font(.system(size: 13, design: .serif))
                        .italic()
                        .foregroundStyle(palette.inkTertiary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 34)
                } else {
                    ScrollViewReader { proxy in
                        ScrollView(showsIndicators: false) {
                            LazyVStack(spacing: 0) {
                                ForEach(Array(list.enumerated()), id: \.element.id) { idx, cmd in
                                    let active = idx == selectedIndex
                                    Button {
                                        cmd.action()
                                        onDismiss()
                                    } label: {
                                        HStack(spacing: 11) {
                                            Image(systemName: cmd.icon)
                                                .font(.system(size: 12, weight: .regular))
                                                .foregroundStyle(active ? palette.inkPrimary : palette.inkSecondary)
                                                .frame(width: 20)

                                            VStack(alignment: .leading, spacing: 1) {
                                                Text(cmd.title)
                                                    .font(.system(size: 12.5, weight: active ? .semibold : .medium))
                                                    .foregroundStyle(palette.inkPrimary)
                                                Text(cmd.subtitle)
                                                    .font(.system(size: 10))
                                                    .foregroundStyle(palette.inkSecondary)
                                                    .lineLimit(1)
                                            }

                                            Spacer()

                                            Text(cmd.category.uppercased())
                                                .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                                                .tracking(0.6)
                                                .foregroundStyle(palette.inkTertiary)

                                            if let shortcut = cmd.shortcut {
                                                Text(shortcut)
                                                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                                                    .foregroundStyle(active ? palette.inkPrimary : palette.inkSecondary)
                                                    .padding(.horizontal, 5.5)
                                                    .padding(.vertical, 2)
                                                    .overlay(
                                                        RoundedRectangle(cornerRadius: 4)
                                                            .strokeBorder(palette.hairlineStrong, lineWidth: 0.75)
                                                    )
                                            }
                                        }
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 9)
                                        .background(active ? palette.surfaceHover : Color.clear)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .id(cmd.id)
                                    .onHover { hovering in
                                        if hovering { selectedIndex = idx }
                                    }
                                    Rectangle().fill(palette.hairline.opacity(0.6)).frame(height: 0.5)
                                }
                            }
                        }
                        .frame(maxHeight: 330)
                        .onChange(of: selectedIndex) { _, newIdx in
                            if list.indices.contains(newIdx) {
                                proxy.scrollTo(list[newIdx].id, anchor: .center)
                            }
                        }
                    }
                }
            }
            .frame(width: 530)
            .background(palette.surfaceElevated)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(palette.hairlineStrong, lineWidth: 1.0)
            )
            .studioBorderBeam(
                active: true,
                enabled: vm.prefs.subtleMotionEnabled,
                cornerRadius: 10,
                tint: palette.amber.opacity(0.75),
                secondaryTint: palette.inkPrimary,
                lineWidth: 1.15,
                duration: 5.5
            )
            .shadow(color: Color.black.opacity(palette.isDark ? 0.55 : 0.16), radius: 26, y: 12)
            .offset(y: -36)
        }
        .onAppear {
            selectedIndex = 0
            isQueryFocused = true
        }
        .onChange(of: query) { _, _ in
            selectedIndex = 0
        }
        .onKeyPress(.upArrow) {
            let count = filteredCommands.count
            guard count > 0 else { return .ignored }
            selectedIndex = (selectedIndex - 1 + count) % count
            return .handled
        }
        .onKeyPress(.downArrow) {
            let count = filteredCommands.count
            guard count > 0 else { return .ignored }
            selectedIndex = (selectedIndex + 1) % count
            return .handled
        }
        .onKeyPress(.escape) {
            onDismiss()
            return .handled
        }
    }

    private func executeSelected() {
        let list = filteredCommands
        guard list.indices.contains(selectedIndex) else { return }
        list[selectedIndex].action()
        onDismiss()
    }
}
