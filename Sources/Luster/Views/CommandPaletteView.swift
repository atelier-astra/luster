import LusterCore
import SwiftUI

/// Liquid Glass keyboard-driven Command Palette (`⌘K`) for instant navigation, scans, pruners, and themes.
struct CommandPaletteView: View {
    let vm: LusterViewModel
    let onDismiss: () -> Void

    @State private var query: String = ""
    @State private var selectedIndex: Int = 0
    @FocusState private var isQueryFocused: Bool

    private var theme: LusterThemeID { vm.prefs.themeID }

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
            PaletteCommand(id: "nav-lens", title: "Go to Space Lens", subtitle: "Proportional storage map", icon: "chart.pie", category: "Navigate", shortcut: "⌘2") {
                vm.isShowingSettings = false; vm.selectedTab = .spaceLens; vm.spaceLens.displayMode = .list
            },
            PaletteCommand(id: "nav-treemap", title: "Open Liquid Glass Treemap", subtitle: "Spatial folder map in Space Lens", icon: "square.grid.3x2", category: "Space Lens", shortcut: nil) {
                vm.isShowingSettings = false; vm.selectedTab = .spaceLens; vm.spaceLens.displayMode = .treemap
            },
            PaletteCommand(id: "nav-dups", title: "Find Exact Duplicate Files", subtitle: "SHA-256 duplicate finder", icon: "doc.on.doc", category: "Space Lens", shortcut: nil) {
                vm.isShowingSettings = false; vm.selectedTab = .spaceLens; vm.spaceLens.displayMode = .duplicates
                if !vm.spaceLens.hasScannedDuplicates { Task { await vm.spaceLens.scanDuplicates() } }
            },
            PaletteCommand(id: "nav-dev", title: "Go to Developer Junk", subtitle: "Build caches, SDKs & toolchain pruners", icon: "hammer", category: "Navigate", shortcut: "⌘3") {
                vm.isShowingSettings = false; vm.selectedTab = .devJunk
            },
            PaletteCommand(id: "nav-apps", title: "Go to Apps & Launch Agents", subtitle: "Uninstall apps, leftovers & login agents", icon: "square.grid.2x2", category: "Navigate", shortcut: "⌘4") {
                vm.isShowingSettings = false; vm.selectedTab = .apps
            },
            PaletteCommand(id: "nav-monitor", title: "Go to Live Monitor", subtitle: "CPU, Memory, Network, Disk I/O & Maintenance", icon: "gauge.with.dots.needle.67percent", category: "Navigate", shortcut: "⌘5") {
                vm.isShowingSettings = false; vm.selectedTab = .monitor
            },
            PaletteCommand(id: "act-scan-smart", title: "Run Smart Care Scan", subtitle: "Inspect caches, logs, previews & Trash", icon: "arrow.clockwise", category: "Actions", shortcut: "⌘R") {
                vm.isShowingSettings = false; vm.selectedTab = .smartCare
                Task { await vm.runSmartCareScan() }
            },
            PaletteCommand(id: "act-scan-dev", title: "Scan Developer Junk", subtitle: "Inspect Xcode, Homebrew, npm, Docker & repos", icon: "hammer.fill", category: "Actions", shortcut: "⇧⌘D") {
                vm.isShowingSettings = false; vm.selectedTab = .devJunk
                Task { await vm.runDevJunkScan() }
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

        for task in MaintenanceTaskKind.allCases {
            cmds.append(
                PaletteCommand(id: "maint-\(task.rawValue)", title: task.title, subtitle: task.subtitle, icon: task.icon, category: "Maintenance", shortcut: nil) {
                    vm.isShowingSettings = false; vm.selectedTab = .monitor
                    Task { await vm.runMaintenance(task) }
                }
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

        cmds.append(
            PaletteCommand(id: "pref-open", title: "Open Studio Preferences", subtitle: "Themes, Menu Bar readout, project roots & exclusions", icon: "gearshape", category: "Studio", shortcut: "⌘,") {
                vm.isShowingSettings = true
            }
        )
        cmds.append(
            PaletteCommand(id: "pref-glass", title: "Toggle Translucent Desktop Glass", subtitle: "Behind-window macOS vibrancy blur", icon: "square.on.square", category: "Studio", shortcut: "⌥⌘G") {
                vm.prefs.isTranslucentGlass.toggle()
            }
        )
        cmds.append(
            PaletteCommand(id: "pref-chime", title: "Toggle Completion Chimes", subtitle: "Harmonic glass chords after scans & cleanups", icon: "speaker.wave.2", category: "Studio", shortcut: "⌥⌘M") {
                vm.prefs.soundEnabled.toggle()
            }
        )

        for t in LusterThemeID.allCases {
            cmds.append(
                PaletteCommand(id: "theme-\(t.rawValue)", title: "Theme: \(t.name)", subtitle: "Switch Luster Liquid Glass palette", icon: "paintpalette", category: "Themes", shortcut: nil) {
                    vm.prefs.themeID = t
                }
            )
        }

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
            Color.black.opacity(0.48)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }

            VStack(spacing: 0) {
                // Search Header
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(theme.accent)
                    TextField("Type a command, scan, tool, or theme…", text: $query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14))
                        .foregroundStyle(Color.white)
                        .focused($isQueryFocused)
                        .onSubmit { executeSelected() }

                    Text("ESC")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.45))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(0.08)))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 13)

                Divider().overlay(Color.white.opacity(0.10))

                // Results List
                let list = filteredCommands
                if list.isEmpty {
                    VStack(spacing: 6) {
                        Text("No matching commands")
                            .font(.system(size: 13, design: .serif))
                            .italic()
                            .foregroundStyle(Color.white.opacity(0.48))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 34)
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(spacing: 3) {
                                ForEach(Array(list.enumerated()), id: \.element.id) { idx, cmd in
                                    let active = idx == selectedIndex
                                    Button {
                                        cmd.action()
                                        onDismiss()
                                    } label: {
                                        HStack(spacing: 11) {
                                            Image(systemName: cmd.icon)
                                                .font(.system(size: 12.5, weight: .medium))
                                                .foregroundStyle(active ? theme.accent : Color.white.opacity(0.65))
                                                .frame(width: 24, height: 24)
                                                .background(
                                                    RoundedRectangle(cornerRadius: 7)
                                                        .fill(active ? theme.accent.opacity(0.18) : Color.white.opacity(0.05))
                                                )

                                            VStack(alignment: .leading, spacing: 1) {
                                                Text(cmd.title)
                                                    .font(.system(size: 12.5, weight: active ? .semibold : .medium))
                                                    .foregroundStyle(Color.white.opacity(active ? 0.98 : 0.85))
                                                Text(cmd.subtitle)
                                                    .font(.system(size: 10))
                                                    .foregroundStyle(Color.white.opacity(0.44))
                                                    .lineLimit(1)
                                            }

                                            Spacer()

                                            Text(cmd.category.uppercased())
                                                .font(.system(size: 8.5, weight: .bold))
                                                .tracking(0.8)
                                                .foregroundStyle(Color.white.opacity(0.35))

                                            if let shortcut = cmd.shortcut {
                                                Text(shortcut)
                                                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                                    .foregroundStyle(active ? theme.accent : Color.white.opacity(0.55))
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(0.07)))
                                            }
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(
                                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                                .fill(active ? theme.accent.opacity(0.16) : Color.clear)
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                                        .strokeBorder(active ? theme.accent.opacity(0.45) : Color.clear, lineWidth: 0.75)
                                                )
                                        )
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .id(cmd.id)
                                    .onHover { hovering in
                                        if hovering { selectedIndex = idx }
                                    }
                                }
                            }
                            .padding(8)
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
            .frame(width: 520)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(theme.baseTop.opacity(0.94))
            )
            .liquidGlass(in: RoundedRectangle(cornerRadius: 20, style: .continuous), tint: theme.accent, fillOpacity: 0.30, elevated: true)
            .shadow(color: Color.black.opacity(0.55), radius: 28, y: 12)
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
