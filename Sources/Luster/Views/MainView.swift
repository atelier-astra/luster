import AppKit
import LusterCore
import SwiftUI
import UniformTypeIdentifiers

struct MainView: View {
    @Bindable var vm: LusterViewModel
    @State private var isDropTargeted = false
    @State private var showFDAPopover = false
    @Namespace private var topTabNamespace

    private var theme: LusterThemeID { vm.prefs.themeID }

    var body: some View {
        ZStack {
            // 1. Living Atelier Astra Liquid Glass Backdrop
            backdropLayer

            // 2. Main Vertical Studio Layout (clean full-height canvas — FDA lives in compact top-right orb)
            VStack(spacing: 14) {
                topNavigationBar
                    .padding(.top, 12)
                    .padding(.horizontal, 20)

                Group {
                    if vm.isShowingSettings {
                        settingsPanel
                    } else {
                        switch vm.selectedTab {
                        case .smartCare:
                            JunkCleanupStudioView(vm: vm, isDevMode: false)
                        case .spaceLens:
                            SpaceLensView(vm: vm)
                        case .devJunk:
                            JunkCleanupStudioView(vm: vm, isDevMode: true)
                        case .apps:
                            AppsManagerView(vm: vm)
                        case .monitor:
                            SystemMonitorView(vm: vm)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 18)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            // 3. Liquid Glass Command Palette (⌘K)
            if vm.isShowingCommandPalette {
                CommandPaletteView(vm: vm) {
                    withAnimation(.easeOut(duration: 0.16)) {
                        vm.isShowingCommandPalette = false
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.98)))
                .zIndex(50)
            }

            // 4. Translucent Drag-and-Drop Overlay (.app -> Uninstaller, Folder -> Space Lens)
            if isDropTargeted {
                ZStack {
                    Color.black.opacity(0.45)
                        .ignoresSafeArea()
                    VStack(spacing: 10) {
                        Image(systemName: "arrow.down.doc.fill")
                            .font(.system(size: 32))
                            .foregroundStyle(theme.accent)
                        Text("Drop to Inspect in Luster")
                            .font(.system(size: 18, design: .serif))
                            .foregroundStyle(Color.white)
                        Text("Drop an .app bundle to inspect & uninstall, or any folder to open in Space Lens")
                            .font(.system(size: 11.5))
                            .foregroundStyle(Color.white.opacity(0.68))
                    }
                    .padding(.horizontal, 36)
                    .padding(.vertical, 28)
                    .liquidGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous), tint: theme.accent, fillOpacity: 0.45, elevated: true)
                    .overlay(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .strokeBorder(theme.accent.opacity(0.8), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                    )
                }
                .transition(.opacity)
                .zIndex(40)
            }

            // 5. Subtle Bottom Toast Status Banner (with True Undo Button)
            if let banner = vm.statusBanner {
                VStack {
                    Spacer()
                    HStack(spacing: 10) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(theme.accent)
                        Text(banner)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color.white)
                            .lineLimit(2)

                        if vm.bannerUndoBatch != nil {
                            Button {
                                Task { await vm.undoLastTrash() }
                            } label: {
                                Label("Undo", systemImage: "arrow.uturn.backward")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(Color(red: 0.04, green: 0.06, blue: 0.10))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(Capsule().fill(theme.accent))
                            }
                            .buttonStyle(LusterTactileButtonStyle())
                            .help("Restore trashed items back to their original paths (⌘Z)")
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .liquidGlass(in: Capsule(), tint: theme.accent, fillOpacity: 0.44, elevated: true)
                    .padding(.bottom, 22)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(30)
            }
        }
        .background(LusterWindowConfigurator())
        .preferredColorScheme(.dark)
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleFileDrop(providers: providers)
        }
        .animation(.easeInOut(duration: 0.35), value: vm.prefs.themeID)
        .animation(.easeInOut(duration: 0.22), value: vm.selectedTab)
        .animation(.easeInOut(duration: 0.22), value: vm.isShowingSettings)
        .animation(.easeInOut(duration: 0.16), value: isDropTargeted)
        .animation(.easeOut(duration: 0.16), value: vm.isShowingCommandPalette)
        .alert("Empty Trash Permanently?", isPresented: $vm.showEmptyTrashConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Empty Trash", role: .destructive) {
                Task { await vm.emptyTrash() }
            }
        } message: {
            Text("\(ByteFormat.count(vm.cleanup.trashItemCount, singular: "item")) totaling \(ByteFormat.string(vm.cleanup.trashBytes)) in ~/.Trash will be permanently deleted to free disk space.")
        }
    }

    private func handleFileDrop(providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) else {
            return false
        }
        let coordinator = vm
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            let url: URL?
            if let data = item as? Data {
                url = URL(dataRepresentation: data, relativeTo: nil)
            } else if let direct = item as? URL {
                url = direct
            } else {
                url = nil
            }
            guard let url else { return }
            Task { @MainActor in
                await coordinator.handleDroppedURLs([url])
            }
        }
        return true
    }

    // MARK: - Backdrop

    private var backdropLayer: some View {
        ZStack {
            if vm.prefs.isTranslucentGlass {
                DesktopBlurBackdrop()
                    .ignoresSafeArea()
            }

            LinearGradient(
                colors: [
                    theme.baseTop.opacity(vm.prefs.isTranslucentGlass ? 0.66 : 1.0),
                    theme.baseMid.opacity(vm.prefs.isTranslucentGlass ? 0.58 : 1.0),
                    theme.baseBottom.opacity(vm.prefs.isTranslucentGlass ? 0.72 : 1.0)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            RadialGradient(
                colors: [theme.accent.opacity(0.14), Color.clear],
                center: UnitPoint(x: 0.16, y: 0.12),
                startRadius: 20,
                endRadius: 520
            )
            .ignoresSafeArea()

            RadialGradient(
                colors: [theme.secondaryAccent.opacity(0.11), Color.clear],
                center: UnitPoint(x: 0.88, y: 0.88),
                startRadius: 20,
                endRadius: 480
            )
            .ignoresSafeArea()
        }
    }

    // MARK: - Top Navigation Bar

    private var topNavigationBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                LusterMark(size: 21, accent: theme.accent)
                VStack(alignment: .leading, spacing: 0.5) {
                    Text("Luster")
                        .font(.system(size: 16, design: .serif))
                        .foregroundStyle(Color.white.opacity(0.94))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    Text("ATELIER ASTRA")
                        .font(.system(size: 7.2, weight: .medium, design: .rounded))
                        .tracking(1.3)
                        .foregroundStyle(Color.white.opacity(0.38))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.leading, 56)

            Spacer(minLength: 6)

            // Sculptural Liquid Glass 5-Tab Capsule with Sliding Glass Indicator
            HStack(spacing: 2) {
                ForEach(LusterTab.allCases) { tab in
                    let selected = !vm.isShowingSettings && vm.selectedTab == tab
                    Button {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                            vm.isShowingSettings = false
                            vm.selectedTab = tab
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 11, weight: .medium))
                            Text(tab.title)
                                .font(.system(size: 11.5, weight: selected ? .semibold : .regular))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .foregroundStyle(selected ? Color.white : Color.white.opacity(0.52))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background {
                            if selected {
                                Capsule()
                                    .fill(
                                        LinearGradient(
                                            colors: [theme.accent.opacity(0.28), theme.accent.opacity(0.10)],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    )
                                    .overlay(
                                        Capsule().strokeBorder(theme.accent.opacity(0.35), lineWidth: 0.7)
                                    )
                                    .matchedGeometryEffect(id: "active-top-tab", in: topTabNamespace)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .liquidGlass(in: Capsule(), tint: theme.accent, fillOpacity: 0.24, elevated: true)

            Spacer(minLength: 6)

            // Compact Right Glass Orbs: FDA Shield (when needed) + Command Palette + Trash + Sound + Glass + Settings
            HStack(spacing: 6) {
                if !vm.cleanup.hasFullDiskAccess {
                    Button {
                        showFDAPopover.toggle()
                    } label: {
                        Image(systemName: "lock.shield.fill")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(LusterSemantic.amber)
                            .frame(width: 30, height: 30)
                            .liquidGlass(in: Circle(), tint: LusterSemantic.amber, fillOpacity: 0.22)
                    }
                    .buttonStyle(LusterTactileButtonStyle())
                    .help("Full Disk Access not granted — click for details")
                    .popover(isPresented: $showFDAPopover, arrowEdge: .bottom) {
                        fdaPopoverContent
                    }
                }

                Button {
                    vm.isShowingCommandPalette = true
                } label: {
                    Image(systemName: "command")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.68))
                        .frame(width: 30, height: 30)
                        .liquidGlass(in: Circle(), tint: .white, fillOpacity: 0.14)
                }
                .buttonStyle(LusterTactileButtonStyle())
                .help("Command Palette (⌘K)")

                Button {
                    vm.showEmptyTrashConfirmation = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: vm.cleanup.trashItemCount > 0 ? "trash.fill" : "trash")
                            .font(.system(size: 11, weight: .medium))
                        if vm.cleanup.trashItemCount > 0 {
                            Text(ByteFormat.string(vm.cleanup.trashBytes))
                                .font(.system(size: 10.5, weight: .semibold))
                                .monospacedDigit()
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .foregroundStyle(vm.cleanup.trashItemCount > 0 ? LusterSemantic.amber : Color.white.opacity(0.45))
                    .padding(.horizontal, vm.cleanup.trashItemCount > 0 ? 9 : 8.5)
                    .frame(height: 30)
                    .liquidGlass(
                        in: Capsule(),
                        tint: vm.cleanup.trashItemCount > 0 ? LusterSemantic.amber : .white,
                        fillOpacity: vm.cleanup.trashItemCount > 0 ? 0.22 : 0.14
                    )
                }
                .buttonStyle(LusterTactileButtonStyle())
                .disabled(vm.cleanup.trashItemCount == 0 || vm.cleanup.isEmptyingTrash)
                .help(vm.cleanup.trashItemCount > 0 ? "Empty Trash (\(ByteFormat.count(vm.cleanup.trashItemCount, singular: "item")) · \(ByteFormat.string(vm.cleanup.trashBytes))) (⌘⇧⌫)" : "Trash is empty")

                Button {
                    vm.prefs.soundEnabled.toggle()
                } label: {
                    Image(systemName: vm.prefs.soundEnabled ? "speaker.wave.2" : "speaker.slash")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(vm.prefs.soundEnabled ? theme.accent : Color.white.opacity(0.45))
                        .frame(width: 30, height: 30)
                        .liquidGlass(in: Circle(), tint: vm.prefs.soundEnabled ? theme.accent : .white, fillOpacity: 0.14)
                }
                .buttonStyle(LusterTactileButtonStyle())
                .help("Toggle Completion Chimes (⌥⌘M)")

                Button {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        vm.prefs.isTranslucentGlass.toggle()
                    }
                } label: {
                    Image(systemName: vm.prefs.isTranslucentGlass ? "square.on.square.intersection.dashed" : "square.on.square")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(vm.prefs.isTranslucentGlass ? theme.accent : Color.white.opacity(0.68))
                        .frame(width: 30, height: 30)
                        .liquidGlass(
                            in: Circle(),
                            tint: vm.prefs.isTranslucentGlass ? theme.accent : .white,
                            fillOpacity: vm.prefs.isTranslucentGlass ? 0.24 : 0.14
                        )
                }
                .buttonStyle(LusterTactileButtonStyle())
                .help("Toggle Translucent Desktop Glass (⌥⌘G)")

                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        vm.isShowingSettings.toggle()
                    }
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(vm.isShowingSettings ? theme.accent : Color.white.opacity(0.68))
                        .frame(width: 30, height: 30)
                        .liquidGlass(
                            in: Circle(),
                            tint: vm.isShowingSettings ? theme.accent : .white,
                            fillOpacity: vm.isShowingSettings ? 0.24 : 0.14
                        )
                }
                .buttonStyle(LusterTactileButtonStyle())
                .help("Studio Preferences (⌘,)")
            }
        }
    }

    // MARK: - Full Disk Access Popover

    private var fdaPopoverContent: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(LusterSemantic.amber)
                Text("Unlock Full Disk Access")
                    .font(.system(size: 14, design: .serif))
                    .foregroundStyle(Color.white)
            }
            Text("macOS restricts Safari caches, Mail data, and ~/.Trash until you enable Luster under Privacy & Security → Full Disk Access.")
                .font(.system(size: 11))
                .foregroundStyle(Color.white.opacity(0.68))
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Button {
                    vm.openFullDiskAccessSettings()
                    showFDAPopover = false
                } label: {
                    Text("Open Privacy Settings")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(Color(red: 0.04, green: 0.06, blue: 0.10))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(LusterSemantic.amber))
                }
                .buttonStyle(LusterTactileButtonStyle())

                Button {
                    vm.cleanup.refreshFullDiskAccessStatus()
                    if vm.cleanup.hasFullDiskAccess {
                        showFDAPopover = false
                        vm.showBanner("Full Disk Access verified — rescanning Mac…")
                        Task { await vm.runSmartCareScan() }
                    }
                } label: {
                    Text("Re-check")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.85))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .liquidGlass(in: Capsule(), tint: .white, fillOpacity: 0.16)
                }
                .buttonStyle(LusterTactileButtonStyle())
            }
        }
        .padding(16)
        .frame(width: 310)
        .background(theme.baseTop)
        .preferredColorScheme(.dark)
    }

    // MARK: - Studio Preferences & Cleanup History Panel

    private var settingsPanel: some View {
        HStack(spacing: 16) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Studio Preferences")
                                .font(.system(size: 20, design: .serif))
                                .foregroundStyle(Color.white)
                            Text("Safety defaults, Menu Bar readout, exclusions, project roots, and themes")
                                .font(.system(size: 11))
                                .foregroundStyle(Color.white.opacity(0.48))
                        }
                        Spacer()
                        Button {
                            vm.isShowingSettings = false
                        } label: {
                            Text("Done")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 6)
                                .liquidGlass(in: Capsule(), tint: theme.accent, fillOpacity: 0.22)
                        }
                        .buttonStyle(LusterTactileButtonStyle())
                        .keyboardShortcut(.cancelAction)
                    }

                    Divider().overlay(Color.white.opacity(0.08))

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Studio Theme")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.80))
                        HStack(spacing: 8) {
                            ForEach(LusterThemeID.allCases) { t in
                                let selected = vm.prefs.themeID == t
                                Button {
                                    vm.prefs.themeID = t
                                } label: {
                                    VStack(spacing: 5) {
                                        Circle()
                                            .fill(LinearGradient(colors: [t.accent, t.secondaryAccent], startPoint: .topLeading, endPoint: .bottomTrailing))
                                            .frame(width: 16, height: 16)
                                            .overlay(Circle().strokeBorder(Color.white.opacity(selected ? 0.9 : 0), lineWidth: 1.4))
                                        Text(t.name)
                                            .font(.system(size: 10, weight: selected ? .semibold : .regular))
                                            .foregroundStyle(selected ? Color.white : Color.white.opacity(0.55))
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(selected ? t.accent.opacity(0.16) : Color.white.opacity(0.04))
                                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(selected ? t.accent.opacity(0.55) : Color.white.opacity(0.07), lineWidth: 0.8))
                                    )
                                }
                                .buttonStyle(LusterTactileButtonStyle())
                            }
                        }
                    }

                    Divider().overlay(Color.white.opacity(0.08))

                    VStack(alignment: .leading, spacing: 7) {
                        Text("Menu Bar Companion Readout")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.84))
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                            ForEach(MenuBarDisplayMode.allCases) { mode in
                                let active = vm.prefs.menuBarMode == mode
                                Button {
                                    vm.setMenuBarMode(mode)
                                } label: {
                                    Text(mode.title)
                                        .font(.system(size: 10.5, weight: active ? .semibold : .regular))
                                        .foregroundStyle(active ? Color.white : Color.white.opacity(0.58))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 6.5)
                                        .background(
                                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                .fill(active ? theme.accent.opacity(0.20) : Color.white.opacity(0.04))
                                                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(active ? theme.accent.opacity(0.55) : Color.white.opacity(0.07), lineWidth: 0.75))
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Divider().overlay(Color.white.opacity(0.08))

                    prefToggle(
                        title: "Safe Trash-First Cleaning",
                        subtitle: "Move cleaned caches & files to Trash with instant Undo instead of immediate delete",
                        isOn: Bindable(vm.prefs).moveToTrashOnly
                    )
                    prefToggle(
                        title: "Launch Menu Bar Companion at Login",
                        subtitle: "Keep lightweight disk & health telemetry available in your macOS menu bar",
                        isOn: Binding(
                            get: { vm.prefs.launchAtLogin },
                            set: { vm.setLaunchAtLogin($0) }
                        )
                    )
                    prefToggle(
                        title: "Quiet Low-Disk & Heavy-Trash Alerts",
                        subtitle: "At most one macOS notification per day when disk < \(vm.prefs.lowDiskAlertThresholdGB) GB or Trash > 5 GB",
                        isOn: Binding(
                            get: { vm.prefs.healthAlertsEnabled },
                            set: { vm.setHealthAlertsEnabled($0) }
                        )
                    )
                    prefToggle(
                        title: "Translucent Frosted Desktop Glass",
                        subtitle: "Subtle behind-window macOS vibrancy blur (⌥⌘G)",
                        isOn: Bindable(vm.prefs).isTranslucentGlass
                    )
                    prefToggle(
                        title: "Harmonic Completion Chimes",
                        subtitle: "Play a quiet synthesized glass chord after scans & cleanups (⌥⌘M)",
                        isOn: Bindable(vm.prefs).soundEnabled
                    )

                    Divider().overlay(Color.white.opacity(0.08))

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Developer Project Folders")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(Color.white.opacity(0.92))
                                Text("Scanned in Dev Junk for .build, target, node_modules, Pods & .venv")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(Color.white.opacity(0.45))
                            }
                            Spacer()
                            Button {
                                vm.chooseProjectRootFolder()
                            } label: {
                                Label("Add Folder", systemImage: "folder.badge.plus")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(Color.white.opacity(0.88))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .liquidGlass(in: Capsule(), tint: theme.accent, fillOpacity: 0.16)
                            }
                            .buttonStyle(LusterTactileButtonStyle())
                        }

                        if vm.prefs.projectRoots.isEmpty {
                            Text("No project roots configured — click Add Folder to include local code workspaces.")
                                .font(.system(size: 11, design: .serif))
                                .italic()
                                .foregroundStyle(Color.white.opacity(0.45))
                        } else {
                            VStack(spacing: 5) {
                                ForEach(vm.prefs.projectRoots, id: \.self) { root in
                                    pathListRow(path: root, icon: "folder", tint: theme.accent) {
                                        vm.prefs.removeProjectRoot(root)
                                    }
                                }
                            }
                        }
                    }

                    Divider().overlay(Color.white.opacity(0.08))

                    VStack(alignment: .leading, spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Never Clean Exclusions (\(vm.prefs.excludedPaths.count))")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.92))
                            Text("Paths excluded from Smart Care, Dev Junk, and Orphaned Leftover scans")
                                .font(.system(size: 10.5))
                                .foregroundStyle(Color.white.opacity(0.45))
                        }

                        if vm.prefs.excludedPaths.isEmpty {
                            Text("No exclusions yet — click the eye-slash icon or right-click any item to exclude it forever.")
                                .font(.system(size: 11, design: .serif))
                                .italic()
                                .foregroundStyle(Color.white.opacity(0.45))
                        } else {
                            VStack(spacing: 5) {
                                ForEach(vm.prefs.excludedPaths, id: \.self) { path in
                                    pathListRow(path: path, icon: "eye.slash", tint: LusterSemantic.amber) {
                                        vm.prefs.removeExclusion(path)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(20)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), tint: theme.accent, fillOpacity: 0.22, elevated: true)

            // Cleanup History Ledger
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Cleanup Ledger")
                        .font(.system(size: 16, design: .serif))
                        .foregroundStyle(Color.white)
                    Spacer()
                    Text(ByteFormat.string(vm.prefs.totalReclaimedAllTime) + " freed")
                        .font(.system(size: 11.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(LusterSemantic.emerald)
                }

                if vm.prefs.totalTrashedAllTime > 0 {
                    Text("\(ByteFormat.string(vm.prefs.totalTrashedAllTime)) moved to Trash (counted as freed once emptied)")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.white.opacity(0.46))
                }

                if vm.prefs.cleanupHistory.isEmpty {
                    Spacer()
                    Text("Your reclaimed space history will appear here after your first cleanup.")
                        .font(.system(size: 12.5, design: .serif))
                        .italic()
                        .foregroundStyle(Color.white.opacity(0.45))
                        .frame(maxWidth: .infinity)
                    Spacer()
                } else {
                    ScrollView {
                        VStack(spacing: 7) {
                            ForEach(vm.prefs.cleanupHistory) { rec in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(rec.summary)
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(Color.white.opacity(0.90))
                                        Text("\(ByteFormat.count(rec.itemsCleaned, singular: "item")) · \(rec.date.formatted(date: .abbreviated, time: .shortened))")
                                            .font(.system(size: 10))
                                            .foregroundStyle(Color.white.opacity(0.44))
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 1) {
                                        Text((rec.wasPermanent ? "+" : "") + ByteFormat.string(rec.reclaimedBytes))
                                            .font(.system(size: 12, weight: .semibold))
                                            .monospacedDigit()
                                            .foregroundStyle(rec.wasPermanent ? LusterSemantic.emerald : LusterSemantic.amber)
                                        Text(rec.wasPermanent ? "FREED" : "TRASHED")
                                            .font(.system(size: 8, weight: .bold))
                                            .tracking(0.8)
                                            .foregroundStyle(Color.white.opacity(0.38))
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.04)))
                            }
                        }
                    }
                }
            }
            .padding(20)
            .frame(width: 340)
            .frame(maxHeight: .infinity)
            .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), tint: theme.secondaryAccent, fillOpacity: 0.20, elevated: true)
        }
    }

    private func pathListRow(path: String, icon: String, tint: Color, onRemove: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundStyle(tint)
            Text(ByteFormat.abbreviateHome(path))
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.85))
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.50))
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(Color.white.opacity(0.06)))
            }
            .buttonStyle(.plain)
            .help("Remove")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(0.04)))
    }

    private func prefToggle(title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.92))
                Text(subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color.white.opacity(0.45))
            }
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(theme.accent)
        }
    }
}

private struct LusterWindowConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            if let window = view.window {
                window.titlebarAppearsTransparent = true
                window.titleVisibility = .hidden
                window.isMovableByWindowBackground = true
                window.backgroundColor = .clear
                window.isOpaque = false
            }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
