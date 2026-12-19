import AppKit
import LusterCore
import SwiftUI
import UniformTypeIdentifiers

struct MainView: View {
    @Bindable var vm: LusterViewModel
    @Environment(\.colorScheme) private var systemColorScheme
    @State private var isDropTargeted = false
    @State private var showFDAPopover = false
    @State private var isHoveringSidebarToggle = false

    private var palette: StudioPalette {
        StudioPalette.resolve(vm.prefs.surfaceMode, systemScheme: systemColorScheme)
    }

    private var translucentCanvasOpacity: Double {
        let level = min(1.0, max(0.0, vm.prefs.translucencyLevel))
        return palette.isDark
            ? max(0.14, 0.96 - 0.80 * level)
            : max(0.22, 0.96 - 0.72 * level)
    }

    private var translucentSidebarOpacity: Double {
        let level = min(1.0, max(0.0, vm.prefs.translucencyLevel))
        return palette.isDark
            ? max(0.08, 0.90 - 0.80 * level)
            : max(0.16, 0.92 - 0.74 * level)
    }

    var body: some View {
        let translucent = vm.prefs.isTranslucentGlass

        return ZStack {
            if translucent {
                StudioVisualEffectBackdrop(material: .underWindowBackground, isDark: palette.isDark)
                    .ignoresSafeArea()
            } else {
                palette.canvas
                    .ignoresSafeArea()
            }

            // 1. Unified Paper / Matte Blackboard Split Studio Shell
            HStack(spacing: 0) {
                sidebarRail
                    .frame(width: vm.isSidebarCollapsed ? 74 : 204)
                    .clipped()

                Rectangle()
                    .fill(palette.hairline)
                    .frame(width: 1)

                ZStack {
                    if translucent {
                        palette.canvas.opacity(translucentCanvasOpacity)
                    } else {
                        palette.canvas
                    }
                    StudioGrainOverlay(isDark: palette.isDark)

                    Group {
                        if vm.isShowingSettings {
                            settingsPanel
                        } else {
                            switch vm.selectedTab {
                            case .smartCare:
                                JunkCleanupStudioView(vm: vm, isDevMode: false, palette: palette)
                            case .spaceLens:
                                SpaceLensView(vm: vm, palette: palette)
                            case .devJunk:
                                JunkCleanupStudioView(vm: vm, isDevMode: true, palette: palette)
                            case .apps:
                                AppsManagerView(vm: vm, palette: palette)
                            case .monitor:
                                SystemMonitorView(vm: vm, palette: palette)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .ignoresSafeArea(.container, edges: .top)
            .animation(.spring(response: 0.26, dampingFraction: 0.86), value: vm.isSidebarCollapsed)

            // 2. Tactile Paper & Blackboard Command Palette (⌘K)
            if vm.isShowingCommandPalette {
                CommandPaletteView(vm: vm, palette: palette) {
                    withAnimation(.easeOut(duration: 0.14)) {
                        vm.isShowingCommandPalette = false
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.985)))
                .zIndex(50)
            }

            // 2b. Fresh-Install Welcome Onboarding (always skippable with Skip / Esc)
            if vm.isShowingOnboarding {
                OnboardingOverlayView(vm: vm, palette: palette) { rescan in
                    withAnimation(.easeOut(duration: 0.16)) {
                        vm.completeOnboarding(rescan: rescan)
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.985)))
                .zIndex(60)
            }

            // 3. Drag-and-Drop Overlay (.app -> Uninstaller, Folder -> Space Lens)
            if isDropTargeted {
                ZStack {
                    Color.black.opacity(palette.isDark ? 0.56 : 0.24)
                        .ignoresSafeArea()
                    VStack(spacing: 10) {
                        Image(systemName: "arrow.down.doc")
                            .font(.system(size: 28, weight: .light))
                            .foregroundStyle(palette.inkPrimary)
                        Text("Drop to Inspect in Luster")
                            .font(.system(size: 19, design: .serif))
                            .foregroundStyle(palette.inkPrimary)
                        Text("Drop an .app bundle to inspect & uninstall, or any folder to open in Space Lens")
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .padding(.horizontal, 36)
                    .padding(.vertical, 28)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(palette.surfaceElevated)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(palette.inkPrimary.opacity(0.45), style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
                            )
                    )
                    .studioBorderBeam(
                        active: isDropTargeted,
                        enabled: vm.prefs.subtleMotionEnabled,
                        cornerRadius: 12,
                        tint: palette.amber,
                        secondaryTint: palette.sage,
                        lineWidth: 1.4,
                        duration: 2.2
                    )
                    .shadow(color: Color.black.opacity(palette.isDark ? 0.45 : 0.14), radius: 22, y: 10)
                }
                .transition(.opacity)
                .zIndex(40)
            }

            // 4. Crisp Bottom Status Toast (with True ⌘Z Undo)
            if let banner = vm.statusBanner {
                VStack {
                    Spacer()
                    HStack(spacing: 10) {
                        StudioLusterMark(size: 14, color: palette.inkPrimary, gleamColor: palette.amber)
                        Text(banner)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(2)

                        if vm.bannerUndoBatch != nil {
                            Button {
                                Task { await vm.undoLastTrash() }
                            } label: {
                                Label("Undo", systemImage: "arrow.uturn.backward")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(palette.ctaInk)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(palette.ctaFill))
                            }
                            .buttonStyle(StudioTactileButtonStyle())
                            .help("Restore trashed items back to their original paths (⌘Z)")
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(palette.surfaceElevated)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(palette.hairlineStrong, lineWidth: 1.0)
                            )
                    )
                    .shadow(color: Color.black.opacity(palette.isDark ? 0.42 : 0.12), radius: 14, y: 6)
                    .padding(.bottom, 22)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(30)
            }
        }
        .background(
            LusterWindowConfigurator(
                isDark: palette.isDark,
                canvasColor: palette.canvas,
                isTranslucent: translucent
            )
        )
        .preferredColorScheme(palette.preferredColorScheme)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            vm.handleAppDidBecomeActive()
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleFileDrop(providers: providers)
        }
        .animation(.easeInOut(duration: 0.20), value: vm.prefs.surfaceMode)
        .animation(.easeInOut(duration: 0.20), value: vm.prefs.isTranslucentGlass)
        .animation(.easeInOut(duration: 0.16), value: vm.selectedTab)
        .animation(.easeInOut(duration: 0.16), value: vm.isShowingSettings)
        .animation(.easeInOut(duration: 0.14), value: isDropTargeted)
        .animation(.easeOut(duration: 0.14), value: vm.isShowingCommandPalette)
        .animation(.easeOut(duration: 0.16), value: vm.isShowingOnboarding)
        .alert("Empty Trash Permanently?", isPresented: $vm.showEmptyTrashConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Empty Trash", role: .destructive) {
                Task { await vm.emptyTrash() }
            }
        } message: {
            Text("\(ByteFormat.count(vm.cleanup.trashItemCount, singular: "item")) totaling \(ByteFormat.string(vm.cleanup.trashBytes)) in ~/.Trash will be permanently deleted to free disk space.")
        }
    }

    // MARK: - Unified Paper / Matte Blackboard Left Sidebar

    private var sidebarRail: some View {
        let collapsed = vm.isSidebarCollapsed
        let translucent = vm.prefs.isTranslucentGlass

        return ZStack {
            if translucent {
                StudioVisualEffectBackdrop(material: .sidebar, isDark: palette.isDark)
                palette.sidebar.opacity(translucentSidebarOpacity)
            } else {
                palette.sidebar
            }
            StudioGrainOverlay(isDark: palette.isDark)

            VStack(alignment: .leading, spacing: 0) {
                // Brand Mark + Collapse / Expand Sidebar Toggle (sits calmly below macOS traffic lights)
                if collapsed {
                    VStack(spacing: 10) {
                        Button {
                            withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                                vm.isSidebarCollapsed = false
                            }
                        } label: {
                            StudioLusterMark(size: 20, color: palette.inkPrimary, gleamColor: palette.amber)
                                .frame(width: 28, height: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Expand Sidebar (⌘\\)")

                        Button {
                            withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                                vm.isSidebarCollapsed = false
                            }
                        } label: {
                            Image(systemName: "sidebar.left")
                                .font(.system(size: 12.5, weight: .regular))
                                .foregroundStyle(isHoveringSidebarToggle ? palette.inkPrimary : palette.inkTertiary)
                                .frame(width: 28, height: 24)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(isHoveringSidebarToggle ? palette.surfaceHover : Color.clear)
                                )
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(StudioTactileButtonStyle())
                        .onHover { isHoveringSidebarToggle = $0 }
                        .help("Expand Sidebar (⌘\\)")

                        Rectangle()
                            .fill(palette.hairline)
                            .frame(width: 24, height: 0.8)
                            .padding(.top, 2)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 44)
                    .padding(.bottom, 12)
                } else {
                    HStack(spacing: 9) {
                        StudioLusterMark(size: 20, color: palette.inkPrimary, gleamColor: palette.amber)

                        Text("Luster")
                            .font(.system(size: 18, design: .serif))
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)

                        Spacer(minLength: 4)

                        Button {
                            withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                                vm.isSidebarCollapsed = true
                            }
                        } label: {
                            Image(systemName: "sidebar.left")
                                .font(.system(size: 12.5, weight: .regular))
                                .foregroundStyle(isHoveringSidebarToggle ? palette.inkPrimary : palette.inkTertiary)
                                .frame(width: 24, height: 24)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(isHoveringSidebarToggle ? palette.surfaceHover : Color.clear)
                                )
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(StudioTactileButtonStyle())
                        .onHover { isHoveringSidebarToggle = $0 }
                        .help("Collapse Sidebar (⌘\\)")
                    }
                    .padding(.top, 44)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 22)
                }

                // Primary 5 Studio Modules
                VStack(spacing: 2) {
                    ForEach(LusterTab.allCases) { tab in
                        sidebarNavRow(tab, collapsed: collapsed)
                    }
                }

                Spacer(minLength: 12)

                // Subtle utility controls (FDA shield if needed, Trash, Command Palette, Preferences)
                VStack(spacing: 2) {
                    if !vm.cleanup.hasFullDiskAccess {
                        Button {
                            showFDAPopover.toggle()
                        } label: {
                            HStack(spacing: 9) {
                                Image(systemName: "lock.shield")
                                    .font(.system(size: collapsed ? 13 : 12, weight: .medium))
                                    .foregroundStyle(palette.amber)
                                    .frame(width: collapsed ? nil : 16)
                                    .frame(maxWidth: collapsed ? .infinity : nil)
                                if !collapsed {
                                    Text("Full Disk Access")
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(palette.amber)
                                        .lineLimit(1)
                                    Spacer()
                                }
                            }
                            .padding(.horizontal, collapsed ? 10 : 18)
                            .padding(.vertical, 6.5)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Unlock Full Disk Access")
                        .popover(isPresented: $showFDAPopover, arrowEdge: .trailing) {
                            fdaPopoverContent
                        }
                    }

                    if vm.cleanup.trashItemCount > 0 {
                        Button {
                            vm.showEmptyTrashConfirmation = true
                        } label: {
                            HStack(spacing: 9) {
                                Image(systemName: "trash")
                                    .font(.system(size: collapsed ? 13 : 12, weight: .regular))
                                    .foregroundStyle(palette.terracotta)
                                    .frame(width: collapsed ? nil : 16)
                                    .frame(maxWidth: collapsed ? .infinity : nil)
                                if !collapsed {
                                    Text("Empty Trash")
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(palette.inkSecondary)
                                        .lineLimit(1)
                                    Spacer()
                                    Text(ByteFormat.string(vm.cleanup.trashBytes))
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(palette.terracotta)
                                }
                            }
                            .padding(.horizontal, collapsed ? 10 : 18)
                            .padding(.vertical, 6.5)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(vm.cleanup.isEmptyingTrash)
                        .help("Empty Trash (\(ByteFormat.string(vm.cleanup.trashBytes)))")
                    }

                    Button {
                        vm.isShowingCommandPalette = true
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: collapsed ? 13 : 12, weight: .regular))
                                .foregroundStyle(palette.inkTertiary)
                                .frame(width: collapsed ? nil : 16)
                                .frame(maxWidth: collapsed ? .infinity : nil)
                            if !collapsed {
                                Text("Commands")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(palette.inkSecondary)
                                    .lineLimit(1)
                                Spacer()
                                Text("⌘K")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(palette.inkTertiary)
                            }
                        }
                        .padding(.horizontal, collapsed ? 10 : 18)
                        .padding(.vertical, 6.5)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Command Palette (⌘K)")

                    Button {
                        withAnimation(.easeOut(duration: 0.16)) {
                            vm.isShowingSettings.toggle()
                        }
                    } label: {
                        HStack(spacing: 0) {
                            Rectangle()
                                .fill(vm.isShowingSettings ? palette.inkPrimary : Color.clear)
                                .frame(width: 2.5, height: 18)
                            HStack(spacing: 9) {
                                Image(systemName: "slider.horizontal.3")
                                    .font(.system(size: collapsed ? 13 : 12, weight: .regular))
                                    .foregroundStyle(vm.isShowingSettings ? palette.inkPrimary : palette.inkTertiary)
                                    .frame(width: collapsed ? nil : 16)
                                    .frame(maxWidth: collapsed ? .infinity : nil)
                                if !collapsed {
                                    Text("Preferences")
                                        .font(.system(size: 11.5, weight: vm.isShowingSettings ? .semibold : .regular))
                                        .foregroundStyle(vm.isShowingSettings ? palette.inkPrimary : palette.inkSecondary)
                                        .lineLimit(1)
                                    Spacer()
                                    Text("⌘,")
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(palette.inkTertiary)
                                }
                            }
                            .padding(.leading, collapsed ? 7.5 : 15.5)
                            .padding(.trailing, collapsed ? 10 : 18)
                            .padding(.vertical, 6.5)
                        }
                        .background(vm.isShowingSettings ? palette.surfaceSubtle : Color.clear)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Preferences (⌘,)")
                }
                .padding(.bottom, 12)

                Rectangle()
                    .fill(palette.hairline)
                    .frame(height: 1)
                    .padding(.horizontal, collapsed ? 12 : 16)

                // Bottom Disk Scale + 1-Click Paper / Blackboard Surface Switcher
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 5) {
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 1.5)
                                    .fill(palette.hairline)
                                RoundedRectangle(cornerRadius: 1.5)
                                    .fill(vm.telemetry.storage.isLowSpace ? palette.terracotta : palette.inkSecondary)
                                    .frame(width: max(6, g.size.width * CGFloat(vm.telemetry.storage.usedFraction)))
                            }
                        }
                        .frame(height: 3.5)

                        if !collapsed {
                            Text("\(ByteFormat.compactGB(vm.telemetry.storage.availableBytes)) free of \(ByteFormat.compactGB(vm.telemetry.storage.totalBytes))")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(palette.inkSecondary)
                                .lineLimit(1)
                        }
                    }
                    .help("\(ByteFormat.compactGB(vm.telemetry.storage.availableBytes)) free of \(ByteFormat.compactGB(vm.telemetry.storage.totalBytes))")

                    if collapsed {
                        VStack(spacing: 6) {
                            Button {
                                vm.prefs.toggleSurfaceMode(currentlyDark: palette.isDark)
                            } label: {
                                Image(systemName: palette.isDark ? "doc.plaintext" : "moon.fill")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(palette.inkSecondary)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 26)
                                    .background(
                                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                                            .fill(palette.surfaceSubtle)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                                    .strokeBorder(palette.hairline, lineWidth: 0.8)
                                            )
                                    )
                            }
                            .buttonStyle(StudioTactileButtonStyle())
                            .help(palette.isDark ? "Switch to Archival Paper (⌥⌘T)" : "Switch to Matte Blackboard (⌥⌘T)")

                            Button {
                                vm.prefs.soundEnabled.toggle()
                            } label: {
                                Image(systemName: vm.prefs.soundEnabled ? "speaker.wave.2" : "speaker.slash")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(vm.prefs.soundEnabled ? palette.inkSecondary : palette.inkTertiary)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 24)
                                    .background(
                                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                                            .fill(palette.surfaceSubtle)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                                    .strokeBorder(palette.hairline, lineWidth: 0.8)
                                            )
                                    )
                            }
                            .buttonStyle(StudioTactileButtonStyle())
                            .help("Toggle Completion Chimes (⌥⌘M)")
                        }
                    } else {
                        HStack(spacing: 6) {
                            Button {
                                vm.prefs.toggleSurfaceMode(currentlyDark: palette.isDark)
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: palette.isDark ? "doc.plaintext" : "moon.fill")
                                        .font(.system(size: 10.5))
                                    Text(palette.isDark ? "Paper" : "Blackboard")
                                        .font(.system(size: 10.5, weight: .medium))
                                        .lineLimit(1)
                                }
                                .foregroundStyle(palette.inkSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 5)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(palette.surfaceSubtle)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                                .strokeBorder(palette.hairline, lineWidth: 0.8)
                                        )
                                )
                            }
                            .buttonStyle(StudioTactileButtonStyle())
                            .help("Switch between Matte Blackboard and Archival Drafting Paper (⌥⌘T)")

                            Button {
                                vm.prefs.soundEnabled.toggle()
                            } label: {
                                Image(systemName: vm.prefs.soundEnabled ? "speaker.wave.2" : "speaker.slash")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(vm.prefs.soundEnabled ? palette.inkSecondary : palette.inkTertiary)
                                    .frame(width: 28, height: 24)
                                    .background(
                                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                                            .fill(palette.surfaceSubtle)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                                    .strokeBorder(palette.hairline, lineWidth: 0.8)
                                            )
                                    )
                            }
                            .buttonStyle(StudioTactileButtonStyle())
                            .help("Toggle Completion Chimes (⌥⌘M)")
                        }
                    }
                }
                .padding(.horizontal, collapsed ? 12 : 16)
                .padding(.vertical, 14)
            }
        }
        .animation(.spring(response: 0.26, dampingFraction: 0.86), value: collapsed)
    }

    private func sidebarNavRow(_ tab: LusterTab, collapsed: Bool) -> some View {
        let active = !vm.isShowingSettings && vm.selectedTab == tab
        let badge = sidebarBadge(for: tab)

        return Button {
            withAnimation(.easeOut(duration: 0.14)) {
                vm.isShowingSettings = false
                vm.selectedTab = tab
            }
        } label: {
            HStack(spacing: 0) {
                Rectangle()
                    .fill(active ? palette.inkPrimary : Color.clear)
                    .frame(width: 2.5, height: 20)

                if collapsed {
                    Image(systemName: tab.icon)
                        .font(.system(size: 14, weight: active ? .medium : .regular))
                        .foregroundStyle(active ? palette.inkPrimary : palette.inkSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.trailing, 2.5)
                        .padding(.vertical, 8.5)
                } else {
                    HStack(spacing: 10) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 12.5, weight: active ? .medium : .regular))
                            .foregroundStyle(active ? palette.inkPrimary : palette.inkSecondary)
                            .frame(width: 16)
                        Text(tab.title)
                            .font(.system(size: 12.5, weight: active ? .semibold : .regular))
                            .foregroundStyle(active ? palette.inkPrimary : palette.inkSecondary)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        if let badge {
                            Text(badge)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(active ? palette.inkSecondary : palette.inkTertiary)
                                .lineLimit(1)
                        }
                    }
                    .padding(.leading, 15.5)
                    .padding(.trailing, 16)
                    .padding(.vertical, 8)
                }
            }
            .background(active ? palette.surfaceSubtle : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(badge != nil ? "\(tab.title) · \(badge!)" : tab.title)
    }

    private func sidebarBadge(for tab: LusterTab) -> String? {
        switch tab {
        case .smartCare:
            return vm.cleanup.smartCareSelectedBytes > 0 ? ByteFormat.string(vm.cleanup.smartCareSelectedBytes) : nil
        case .spaceLens:
            return vm.spaceLens.totalBytes > 0 ? ByteFormat.compactGB(vm.spaceLens.totalBytes) : nil
        case .devJunk:
            let total = vm.cleanup.devJunkTotalBytes + vm.cleanup.dockerOverview.safeDeadReclaimableBytes + vm.cleanup.localLLMOverview.deadBytes
            return total > 0 ? ByteFormat.string(total) : nil
        case .apps:
            return vm.apps.installedApps.isEmpty ? nil : "\(vm.apps.installedApps.count)"
        case .monitor:
            return vm.telemetry.hasCPUReading ? "\(Int(vm.telemetry.cpu.totalPercent.rounded()))%" : nil
        }
    }

    // MARK: - Full Disk Access Popover

    private var fdaPopoverContent: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Image(systemName: "lock.shield")
                    .font(.system(size: 15))
                    .foregroundStyle(palette.amber)
                Text("Unlock Full Disk Access")
                    .font(.system(size: 15, design: .serif))
                    .foregroundStyle(palette.inkPrimary)
            }
            Text("macOS restricts Safari caches, Mail data, and ~/.Trash until you enable Luster under Privacy & Security → Full Disk Access.")
                .font(.system(size: 11.5))
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Button {
                    vm.openFullDiskAccessSettings()
                    showFDAPopover = false
                } label: {
                    Text("Open Privacy Settings")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.ctaInk)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 5).fill(palette.ctaFill))
                }
                .buttonStyle(StudioTactileButtonStyle())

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
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 5)
                                .strokeBorder(palette.hairlineStrong, lineWidth: 0.9)
                        )
                }
                .buttonStyle(StudioTactileButtonStyle())
            }
        }
        .padding(16)
        .frame(width: 310)
        .background(palette.surfaceElevated)
        .preferredColorScheme(palette.preferredColorScheme)
    }

    // MARK: - Studio Preferences & Ruled Cleanup Ledger

    private var settingsPanel: some View {
        HStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Preferences")
                                .font(.system(size: 28, design: .serif))
                                .foregroundStyle(palette.inkPrimary)
                            Text("Studio surface, safety defaults, Menu Bar readout, project roots, and exclusions")
                                .font(.system(size: 11.5))
                                .foregroundStyle(palette.inkSecondary)
                        }
                        Spacer()
                        Button {
                            vm.isShowingSettings = false
                        } label: {
                            Text("Done")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(palette.ctaInk)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 6)
                                .background(RoundedRectangle(cornerRadius: 6).fill(palette.ctaFill))
                        }
                        .buttonStyle(StudioTactileButtonStyle())
                        .keyboardShortcut(.cancelAction)
                    }

                    Rectangle().fill(palette.hairline).frame(height: 1)

                    // Studio Surface Picker (Matte Blackboard / Archival Drafting Paper / Match macOS)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("STUDIO SURFACE")
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .tracking(1.1)
                            .foregroundStyle(palette.inkTertiary)

                        HStack(spacing: 10) {
                            ForEach(LusterSurfaceMode.allCases) { mode in
                                let active = vm.prefs.surfaceMode == mode
                                Button {
                                    vm.prefs.surfaceMode = mode
                                } label: {
                                    VStack(alignment: .leading, spacing: 5) {
                                        HStack(spacing: 6) {
                                            surfaceSwatch(for: mode)
                                            Text(mode.title)
                                                .font(.system(size: 12, weight: active ? .semibold : .medium))
                                                .foregroundStyle(palette.inkPrimary)
                                        }
                                        Text(mode.subtitle)
                                            .font(.system(size: 10))
                                            .foregroundStyle(palette.inkSecondary)
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(11)
                                    .background(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .fill(active ? palette.surfaceElevated : palette.surfaceSubtle)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                    .strokeBorder(active ? palette.inkPrimary : palette.hairline, lineWidth: active ? 1.2 : 0.8)
                                            )
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        prefToggle(
                            title: "Translucent Window Surface",
                            subtitle: "Frosted behind-window blur that lets your wallpaper softly show through Blackboard or Paper",
                            isOn: Bindable(vm.prefs).isTranslucentGlass
                        )
                        .padding(.top, 6)

                        if vm.prefs.isTranslucentGlass {
                            StudioDraftingSlider(
                                title: "Translucency Intensity",
                                value: Bindable(vm.prefs).translucencyLevel,
                                palette: palette,
                                defaultValue: 1.0
                            )
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        }

                        prefToggle(
                            title: "Subtle Studio Motion (Beta)",
                            subtitle: "Dotted orbital scan/clean indicators, active hairline border beams & rolling counters (0% idle CPU)",
                            isOn: Bindable(vm.prefs).subtleMotionEnabled
                        )
                        .padding(.top, 4)

                        // Live Beta Motion Lab Preview (visible only inside Preferences)
                        VStack(spacing: 10) {
                            HStack(spacing: 8) {
                                StudioOrbPill(
                                    text: "Working…",
                                    kind: .working,
                                    palette: palette,
                                    enabled: vm.prefs.subtleMotionEnabled,
                                    orbSize: 26,
                                    expandToFill: true
                                )
                                StudioOrbPill(
                                    text: "Solving…",
                                    kind: .scanning,
                                    palette: palette,
                                    enabled: vm.prefs.subtleMotionEnabled,
                                    orbSize: 26,
                                    expandToFill: true
                                )
                                StudioOrbPill(
                                    text: "Cleaning…",
                                    kind: .cleaning,
                                    palette: palette,
                                    enabled: vm.prefs.subtleMotionEnabled,
                                    orbSize: 26,
                                    expandToFill: true
                                )
                            }

                            // Mini Mechanic Pixel-Mosaic Loader Preview (matches Space Lens & Apps scan backdrop)
                            StudioMosaicLoader(
                                statusText: "Mapping storage…",
                                orbKind: .scanning,
                                palette: palette,
                                enabled: vm.prefs.subtleMotionEnabled,
                                cellSize: 11,
                                showStatusPill: false
                            )
                            .frame(height: 54)
                            .overlay(alignment: .center) {
                                Text("MECHANIC MOSAIC · SCAN REVEAL")
                                    .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                                    .tracking(1.1)
                                    .foregroundStyle(palette.inkSecondary)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 3.5)
                                    .background(Capsule().fill(palette.surfaceElevated.opacity(0.88)))
                                    .overlay(Capsule().strokeBorder(palette.hairline, lineWidth: 0.75))
                            }
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(palette.surfaceSubtle)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .strokeBorder(palette.hairline, lineWidth: 0.8)
                                    )
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .studioBorderBeam(
                                active: true,
                                enabled: vm.prefs.subtleMotionEnabled,
                                cornerRadius: 7,
                                tint: palette.amber.opacity(0.82),
                                secondaryTint: palette.sage,
                                lineWidth: 1.15,
                                duration: 3.8
                            )
                        }
                        .padding(.top, 4)
                    }

                    Rectangle().fill(palette.hairline).frame(height: 1)

                    // Menu Bar Companion Readout
                    VStack(alignment: .leading, spacing: 8) {
                        Text("MENU BAR READOUT")
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .tracking(1.1)
                            .foregroundStyle(palette.inkTertiary)

                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                            ForEach(MenuBarDisplayMode.allCases) { mode in
                                let active = vm.prefs.menuBarMode == mode
                                Button {
                                    vm.setMenuBarMode(mode)
                                } label: {
                                    Text(mode.title)
                                        .font(.system(size: 11, weight: active ? .semibold : .regular))
                                        .foregroundStyle(active ? palette.ctaInk : palette.inkSecondary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 6.5)
                                        .background(
                                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                                .fill(active ? palette.ctaFill : Color.clear)
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                                        .strokeBorder(active ? palette.ctaFill : palette.hairlineStrong, lineWidth: 0.8)
                                                )
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Rectangle().fill(palette.hairline).frame(height: 1)

                    // Smart Care Auto-Refresh Cadence
                    VStack(alignment: .leading, spacing: 8) {
                        Text("SMART CARE AUTO-REFRESH")
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .tracking(1.1)
                            .foregroundStyle(palette.inkTertiary)

                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                            ForEach(SmartCareAutoRefreshMode.allCases) { mode in
                                let active = vm.prefs.smartCareAutoRefresh == mode
                                Button {
                                    vm.prefs.smartCareAutoRefresh = mode
                                } label: {
                                    Text(mode.title)
                                        .font(.system(size: 11, weight: active ? .semibold : .regular))
                                        .foregroundStyle(active ? palette.ctaInk : palette.inkSecondary)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 6.5)
                                        .background(
                                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                                .fill(active ? palette.ctaFill : Color.clear)
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                                        .strokeBorder(active ? palette.ctaFill : palette.hairlineStrong, lineWidth: 0.8)
                                                )
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        Text(vm.prefs.smartCareAutoRefresh.subtitle)
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Rectangle().fill(palette.hairline).frame(height: 1)

                    VStack(spacing: 12) {
                        prefToggle(
                            title: "Safe Trash-First Cleaning",
                            subtitle: "Move cleaned caches & files to Trash with instant ⌘Z Undo instead of immediate delete",
                            isOn: Bindable(vm.prefs).moveToTrashOnly
                        )
                        prefToggle(
                            title: "Launch Menu Bar Companion at Login",
                            subtitle: "Keep lightweight disk & health telemetry available in your macOS menu bar",
                            isOn: Binding(get: { vm.prefs.launchAtLogin }, set: { vm.setLaunchAtLogin($0) })
                        )
                        prefToggle(
                            title: "Quiet Low-Disk & Heavy-Trash Alerts",
                            subtitle: "At most one macOS notification per day when disk < \(vm.prefs.lowDiskAlertThresholdGB) GB or Trash > 5 GB",
                            isOn: Binding(get: { vm.prefs.healthAlertsEnabled }, set: { vm.setHealthAlertsEnabled($0) })
                        )
                        prefToggle(
                            title: "Harmonic Completion Chimes",
                            subtitle: "Play a quiet synthesized glass chord after scans & cleanups (⌥⌘M)",
                            isOn: Bindable(vm.prefs).soundEnabled
                        )
                    }

                    Rectangle().fill(palette.hairline).frame(height: 1)

                    // Developer Project Folders
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Developer Project Folders")
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundStyle(palette.inkPrimary)
                                Text("Scanned in Dev Junk for .build, target, node_modules, Pods & .venv")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(palette.inkSecondary)
                            }
                            Spacer()
                            Button {
                                vm.chooseProjectRootFolder()
                            } label: {
                                Label("Add Folder", systemImage: "folder.badge.plus")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(palette.inkPrimary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(
                                        RoundedRectangle(cornerRadius: 5)
                                            .strokeBorder(palette.hairlineStrong, lineWidth: 0.85)
                                    )
                            }
                            .buttonStyle(StudioTactileButtonStyle())
                        }

                        if vm.prefs.projectRoots.isEmpty {
                            Text("No project roots configured — click Add Folder to include local code workspaces.")
                                .font(.system(size: 11.5, design: .serif))
                                .italic()
                                .foregroundStyle(palette.inkTertiary)
                        } else {
                            VStack(spacing: 0) {
                                ForEach(vm.prefs.projectRoots, id: \.self) { root in
                                    pathListRow(path: root, icon: "folder", tint: palette.inkSecondary) {
                                        vm.prefs.removeProjectRoot(root)
                                    }
                                    Rectangle().fill(palette.hairline).frame(height: 0.75)
                                }
                            }
                        }
                    }

                    Rectangle().fill(palette.hairline).frame(height: 1)

                    // Never Clean Exclusions
                    VStack(alignment: .leading, spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Never Clean Exclusions (\(vm.prefs.excludedPaths.count))")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(palette.inkPrimary)
                            Text("Paths excluded from Smart Care, Dev Junk, Local LLMs, and Orphaned Leftovers")
                                .font(.system(size: 10.5))
                                .foregroundStyle(palette.inkSecondary)
                        }

                        if vm.prefs.excludedPaths.isEmpty {
                            Text("No exclusions yet — click the eye-slash icon or right-click any item to exclude it forever.")
                                .font(.system(size: 11.5, design: .serif))
                                .italic()
                                .foregroundStyle(palette.inkTertiary)
                        } else {
                            VStack(spacing: 0) {
                                ForEach(vm.prefs.excludedPaths, id: \.self) { path in
                                    pathListRow(path: path, icon: "eye.slash", tint: palette.amber) {
                                        vm.prefs.removeExclusion(path)
                                    }
                                    Rectangle().fill(palette.hairline).frame(height: 0.75)
                                }
                            }
                        }
                    }

                    Rectangle().fill(palette.hairline).frame(height: 1)

                    HStack {
                        VStack(alignment: .leading, spacing: 1.5) {
                            Text("Welcome Onboarding")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(palette.inkPrimary)
                            Text("Revisit surface choice, Full Disk Access setup, and key shortcuts")
                                .font(.system(size: 10.5))
                                .foregroundStyle(palette.inkSecondary)
                        }
                        Spacer()
                        Button {
                            withAnimation(.easeOut(duration: 0.16)) {
                                vm.replayOnboarding()
                            }
                        } label: {
                            Text("Replay…")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(palette.inkPrimary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(palette.hairlineStrong, lineWidth: 0.85))
                        }
                        .buttonStyle(StudioTactileButtonStyle())
                    }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 26)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Rectangle().fill(palette.hairline).frame(width: 1)

            // Right Ruled Cleanup Ledger Column
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Cleanup Ledger")
                        .font(.system(size: 18, design: .serif))
                        .foregroundStyle(palette.inkPrimary)
                    Spacer()
                    Text(ByteFormat.string(vm.prefs.totalReclaimedAllTime) + " freed")
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.sage)
                }

                if vm.prefs.totalTrashedAllTime > 0 {
                    Text("\(ByteFormat.string(vm.prefs.totalTrashedAllTime)) moved to Trash (counted as freed once emptied)")
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkSecondary)
                }

                Rectangle().fill(palette.hairline).frame(height: 1)

                if vm.prefs.cleanupHistory.isEmpty {
                    Spacer()
                    Text("Your reclaimed space history will appear here after your first cleanup.")
                        .font(.system(size: 13, design: .serif))
                        .italic()
                        .foregroundStyle(palette.inkTertiary)
                        .frame(maxWidth: .infinity)
                    Spacer()
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 0) {
                            ForEach(vm.prefs.cleanupHistory) { rec in
                                HStack(alignment: .top) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(rec.summary)
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(palette.inkPrimary)
                                        Text("\(ByteFormat.count(rec.itemsCleaned, singular: "item")) · \(rec.date.formatted(date: .abbreviated, time: .shortened))")
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundStyle(palette.inkTertiary)
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 2) {
                                        Text((rec.wasPermanent ? "+" : "") + ByteFormat.string(rec.reclaimedBytes))
                                            .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                            .foregroundStyle(rec.wasPermanent ? palette.sage : palette.amber)
                                        StudioStampBadge(
                                            text: rec.wasPermanent ? "FREED" : "TRASHED",
                                            tint: rec.wasPermanent ? palette.sage : palette.amber
                                        )
                                    }
                                }
                                .padding(.vertical, 9)
                                Rectangle().fill(palette.hairline).frame(height: 0.75)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 26)
            .frame(width: 316)
            .frame(maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func surfaceSwatch(for mode: LusterSurfaceMode) -> some View {
        switch mode {
        case .blackboard:
            Circle()
                .fill(StudioPalette.blackboard.canvas)
                .overlay(Circle().strokeBorder(palette.hairlineStrong, lineWidth: 1))
                .frame(width: 13, height: 13)
        case .paper:
            Circle()
                .fill(StudioPalette.paper.canvas)
                .overlay(Circle().strokeBorder(palette.hairlineStrong, lineWidth: 1))
                .frame(width: 13, height: 13)
        case .system:
            ZStack {
                Circle().fill(StudioPalette.paper.canvas)
                Circle()
                    .trim(from: 0, to: 0.5)
                    .fill(StudioPalette.blackboard.canvas)
                    .rotationEffect(.degrees(90))
                Circle().strokeBorder(palette.hairlineStrong, lineWidth: 1)
            }
            .frame(width: 13, height: 13)
        }
    }

    private func pathListRow(path: String, icon: String, tint: Color, onRemove: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundStyle(tint)
            Text(ByteFormat.abbreviateHome(path))
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Remove")
        }
        .padding(.vertical, 7)
    }

    private func prefToggle(title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(palette.inkPrimary)
                Text(subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.inkSecondary)
            }
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(palette.sage)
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
}

private struct LusterWindowConfigurator: NSViewRepresentable {
    let isDark: Bool
    let canvasColor: Color
    let isTranslucent: Bool

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            apply(to: view.window)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            apply(to: nsView.window)
        }
    }

    @MainActor
    private func apply(to window: NSWindow?) {
        guard let window else { return }
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        window.isOpaque = !isTranslucent
        window.backgroundColor = isTranslucent ? .clear : NSColor(canvasColor)
        window.invalidateShadow()
    }
}
