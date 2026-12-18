import AppKit
import LusterCore
import SwiftUI

/// Installed Applications Uninstaller (with Bundle vs Library split ruler, Reset App Data, & per-artifact selection),
/// Orphaned Leftovers, and Launch Agents controller — styled in Paper & Blackboard.
struct AppsManagerView: View {
    let vm: LusterViewModel
    let palette: StudioPalette

    @State private var appToUninstall: InstalledAppItem?
    @State private var appToResetData: InstalledAppItem?
    @State private var leftoverToTrash: OrphanedLeftoverItem?
    @State private var agentToTrash: LaunchAgentItem?
    @State private var includeSupportOnUninstall = true
    @State private var copiedBundleID: String?
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            topHeaderBar
                .padding(.horizontal, 28)
                .padding(.top, 24)
                .padding(.bottom, 14)

            Rectangle().fill(palette.hairline).frame(height: 1)

            if vm.apps.isScanning && !vm.apps.hasScanned {
                Spacer()
                VStack(spacing: 12) {
                    StudioOrbIndicator(kind: .scanning, palette: palette, size: 34, enabled: vm.prefs.subtleMotionEnabled)
                    Text("Indexing installed applications, containers & leftovers…")
                        .font(.system(size: 13, design: .serif))
                        .italic()
                        .foregroundStyle(palette.inkSecondary)
                }
                Spacer()
            } else if vm.apps.appsSubTab == 0 {
                HStack(spacing: 0) {
                    appListPanel
                        .frame(width: 316)
                    Rectangle().fill(palette.hairline).frame(width: 1)
                    appDetailPanel
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else if vm.apps.appsSubTab == 1 {
                leftoversPanel
            } else {
                launchAgentsPanel
            }
        }
        .focusable()
        .focusEffectDisabled()
        .onKeyPress(.upArrow) {
            guard vm.apps.appsSubTab == 0 && !isSearchFocused else { return .ignored }
            vm.apps.selectAdjacentApp(delta: -1)
            return .handled
        }
        .onKeyPress(.downArrow) {
            guard vm.apps.appsSubTab == 0 && !isSearchFocused else { return .ignored }
            vm.apps.selectAdjacentApp(delta: 1)
            return .handled
        }
        .onChange(of: vm.focusAppSearchTrigger) { _, _ in
            vm.apps.appsSubTab = 0
            isSearchFocused = true
        }
        .onAppear {
            if !vm.apps.hasScanned && !vm.apps.isScanning {
                Task { await vm.runAppsScan() }
            }
        }
        .alert("Move \(appToUninstall?.name ?? "App") to Trash?", isPresented: Binding(
            get: { appToUninstall != nil },
            set: { if !$0 { appToUninstall = nil } }
        )) {
            Button("Cancel", role: .cancel) { appToUninstall = nil }
            Button("Move to Trash", role: .destructive) {
                if let app = appToUninstall {
                    let include = includeSupportOnUninstall
                    appToUninstall = nil
                    Task { await vm.uninstallApp(app, includeSupport: include) }
                }
            }
        } message: {
            if let app = appToUninstall {
                let selectedSupport = app.selectedSupportArtifacts
                let selectedTotal = app.bundleSizeBytes + app.selectedSupportBytes
                Text(
                    includeSupportOnUninstall && !selectedSupport.isEmpty
                        ? "\(app.name) plus \(ByteFormat.count(selectedSupport.count, singular: "selected Library item")) (\(ByteFormat.string(selectedTotal))) will be safely moved to Trash."
                        : "\(app.name) (\(ByteFormat.string(app.bundleSizeBytes))) will be safely moved to Trash."
                )
            }
        }
        .alert("Reset \(appToResetData?.name ?? "App") Data?", isPresented: Binding(
            get: { appToResetData != nil },
            set: { if !$0 { appToResetData = nil } }
        )) {
            Button("Cancel", role: .cancel) { appToResetData = nil }
            Button("Reset Data to Trash", role: .destructive) {
                if let app = appToResetData {
                    appToResetData = nil
                    Task { await vm.resetAppData(app) }
                }
            }
        } message: {
            if let app = appToResetData {
                Text("\(app.name).app will stay installed, while \(ByteFormat.count(app.selectedSupportArtifacts.count, singular: "selected Library folder/file")) (\(ByteFormat.string(app.selectedSupportBytes))) will be moved to Trash with instant ⌘Z Undo.")
            }
        }
        .alert("Move Leftover to Trash?", isPresented: Binding(
            get: { leftoverToTrash != nil },
            set: { if !$0 { leftoverToTrash = nil } }
        )) {
            Button("Cancel", role: .cancel) { leftoverToTrash = nil }
            Button("Move to Trash", role: .destructive) {
                if let item = leftoverToTrash {
                    leftoverToTrash = nil
                    Task { await vm.trashOrphanedLeftover(item) }
                }
            }
        } message: {
            if let item = leftoverToTrash {
                Text("\(item.bundleID) (\(ByteFormat.string(item.sizeBytes))) at \(ByteFormat.abbreviateHome(item.path)) will be moved to Trash.")
            }
        }
        .alert("Unload & Trash Launch Agent?", isPresented: Binding(
            get: { agentToTrash != nil },
            set: { if !$0 { agentToTrash = nil } }
        )) {
            Button("Cancel", role: .cancel) { agentToTrash = nil }
            Button("Unload & Move to Trash", role: .destructive) {
                if let agent = agentToTrash {
                    agentToTrash = nil
                    Task { await vm.trashLaunchAgent(agent) }
                }
            }
        } message: {
            if let agent = agentToTrash {
                Text("Luster will unload \(agent.label) via launchctl bootout and move its plist to Trash.")
            }
        }
    }

    // MARK: - Top Header Bar

    private var topHeaderBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 0) {
                subTabButton("Applications (\(vm.apps.installedApps.count))", index: 0)
                Rectangle().fill(palette.hairlineStrong).frame(width: 0.75)
                subTabButton("Leftovers (\(vm.apps.orphanedLeftovers.count))", index: 1)
                Rectangle().fill(palette.hairlineStrong).frame(width: 0.75)
                subTabButton("Launch Agents (\(vm.apps.launchAgents.count))", index: 2)
            }
            .background(palette.surfaceElevated.opacity(0.65))
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(palette.hairlineStrong, lineWidth: 0.85))
            .fixedSize(horizontal: true, vertical: true)

            if vm.apps.appsSubTab == 0 {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkTertiary)
                    TextField("Filter applications… (⌘F)", text: Bindable(vm.apps).searchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.inkPrimary)
                        .focused($isSearchFocused)
                    if !vm.apps.searchQuery.isEmpty {
                        Button { vm.apps.searchQuery = "" } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 9.5))
                                .foregroundStyle(palette.inkTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .frame(maxWidth: 205, minHeight: 27, maxHeight: 27)
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(palette.hairlineStrong, lineWidth: 0.85))

                Menu {
                    ForEach(AppSortMode.allCases) { mode in
                        Button { vm.apps.sortMode = mode } label: {
                            if vm.apps.sortMode == mode {
                                Label(mode.title, systemImage: "checkmark")
                            } else {
                                Text(mode.title)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.arrow.down").font(.system(size: 9.5))
                        Text(vm.apps.sortMode.title).font(.system(size: 11, weight: .medium))
                    }
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 10)
                    .frame(height: 27)
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(palette.hairlineStrong, lineWidth: 0.85))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }

            Spacer(minLength: 4)

            Button {
                Task { await vm.runAppsScan() }
            } label: {
                HStack(spacing: 5) {
                    if vm.apps.isScanning {
                        StudioOrbIndicator(kind: .scanning, palette: palette, size: 13, enabled: vm.prefs.subtleMotionEnabled)
                    } else {
                        Image(systemName: "arrow.clockwise").font(.system(size: 10))
                    }
                    Text(vm.apps.isScanning ? "Scanning…" : "Refresh").font(.system(size: 11, weight: .medium))
                }
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 10)
                .frame(height: 27)
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(palette.hairlineStrong, lineWidth: 0.85))
                .studioBorderBeam(
                    active: vm.apps.isScanning,
                    enabled: vm.prefs.subtleMotionEnabled,
                    cornerRadius: 5,
                    tint: palette.amber,
                    secondaryTint: palette.inkPrimary,
                    lineWidth: 1.2,
                    duration: 2.0
                )
            }
            .buttonStyle(StudioTactileButtonStyle())
            .disabled(vm.apps.isScanning)
        }
    }

    private func subTabButton(_ title: String, index: Int) -> some View {
        let active = vm.apps.appsSubTab == index
        return Button {
            withAnimation(.easeOut(duration: 0.14)) {
                vm.apps.appsSubTab = index
            }
        } label: {
            Text(title)
                .font(.system(size: 11, weight: active ? .semibold : .regular))
                .foregroundStyle(active ? palette.ctaInk : palette.inkSecondary)
                .padding(.horizontal, 11)
                .padding(.vertical, 5.5)
                .background(active ? palette.ctaFill : Color.clear)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Installed Applications Ruled List

    private var appListPanel: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(spacing: 0) {
                ForEach(vm.apps.filteredApps) { app in
                    let selected = vm.apps.selectedApp?.id == app.id
                    Button {
                        vm.apps.selectedAppID = app.id
                    } label: {
                        HStack(spacing: 0) {
                            Rectangle()
                                .fill(selected ? palette.inkPrimary : Color.clear)
                                .frame(width: 2.5)

                            HStack(spacing: 10) {
                                Image(nsImage: vm.apps.icon(for: app.path))
                                    .resizable()
                                    .frame(width: 26, height: 26)

                                VStack(alignment: .leading, spacing: 1.5) {
                                    HStack(spacing: 5) {
                                        Text(app.name)
                                            .font(.system(size: 12.5, weight: selected ? .semibold : .medium))
                                            .foregroundStyle(palette.inkPrimary)
                                            .lineLimit(1)
                                        if app.isRunning {
                                            Circle()
                                                .fill(palette.sage)
                                                .frame(width: 5.5, height: 5.5)
                                                .help("Currently running")
                                        }
                                    }
                                    Text(appSubtitle(app))
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(palette.inkTertiary)
                                        .lineLimit(1)
                                }

                                Spacer()

                                Text(ByteFormat.string(app.totalBytes))
                                    .font(.system(size: 11.5, weight: selected ? .semibold : .regular, design: .monospaced))
                                    .foregroundStyle(selected ? palette.inkPrimary : palette.inkSecondary)
                            }
                            .padding(.leading, 14)
                            .padding(.trailing, 18)
                            .padding(.vertical, 9)
                        }
                        .studioLedgerRow(palette: palette, isSelected: selected)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Rectangle().fill(palette.hairline).frame(height: 0.75)
                }
            }
        }
    }

    private func appSubtitle(_ app: InstalledAppItem) -> String {
        let supportText = ByteFormat.count(app.supportArtifacts.count, singular: "support file")
        if app.version.isEmpty {
            return "\(app.parentLocation) · \(supportText)"
        }
        return "v\(app.version) · \(supportText)"
    }

    // MARK: - Application Detail Inspector

    private var appDetailPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let app = vm.apps.selectedApp {
                HStack(spacing: 14) {
                    Image(nsImage: vm.apps.icon(for: app.path))
                        .resizable()
                        .frame(width: 48, height: 48)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 7) {
                            Text(app.name)
                                .font(.system(size: 24, design: .serif))
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                            if app.isRunning {
                                StudioStampBadge(text: "RUNNING", tint: palette.sage)
                            }
                            if app.isAppleBundle && !app.isSystemProtected {
                                StudioStampBadge(text: "APPLE", tint: palette.slate)
                            }
                        }
                        if !app.bundleID.isEmpty {
                            Button {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(app.bundleID, forType: .string)
                                copiedBundleID = app.bundleID
                                Task {
                                    try? await Task.sleep(for: .seconds(1.5))
                                    if copiedBundleID == app.bundleID { copiedBundleID = nil }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Text(copiedBundleID == app.bundleID ? "Copied Bundle ID" : app.bundleID)
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(copiedBundleID == app.bundleID ? palette.sage : palette.inkSecondary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                    Image(systemName: copiedBundleID == app.bundleID ? "checkmark" : "doc.on.doc")
                                        .font(.system(size: 8.5))
                                        .foregroundStyle(copiedBundleID == app.bundleID ? palette.sage : palette.inkTertiary)
                                }
                            }
                            .buttonStyle(.plain)
                            .help("Click to copy bundle identifier")
                        }
                        HStack(spacing: 6) {
                            if !app.version.isEmpty {
                                Text("v\(app.version)")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(palette.inkTertiary)
                            }
                            if let mod = app.lastModified {
                                Text("· \(mod.formatted(date: .abbreviated, time: .omitted))")
                                    .font(.system(size: 10))
                                    .foregroundStyle(palette.inkTertiary)
                            }
                        }
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(ByteFormat.string(app.totalBytes))
                            .font(.system(size: 24, design: .serif))
                            .monospacedDigit()
                            .foregroundStyle(palette.inkPrimary)
                        Text(app.parentLocation)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(palette.inkTertiary)
                    }
                }

                // Bundle vs. Library Data Drafting Split Ruler
                if app.totalBytes > 0 {
                    let bundleShare = Double(app.bundleSizeBytes) / Double(max(1, app.totalBytes))
                    let dataShare = Double(app.supportBytes) / Double(max(1, app.totalBytes))

                    VStack(alignment: .leading, spacing: 6) {
                        DraftingRulerMeter(
                            segments: [
                                .init(id: "bundle", fraction: bundleShare, color: palette.slate),
                                .init(id: "data", fraction: dataShare, color: palette.amber)
                            ],
                            palette: palette,
                            tickCount: 40
                        )

                        HStack(spacing: 16) {
                            HStack(spacing: 5) {
                                Rectangle().fill(palette.slate).frame(width: 8, height: 8)
                                Text("App Bundle \(ByteFormat.string(app.bundleSizeBytes)) (\(Int((bundleShare * 100).rounded()))%)")
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(palette.inkSecondary)
                            }
                            HStack(spacing: 5) {
                                Rectangle().fill(palette.amber).frame(width: 8, height: 8)
                                Text("Library Data \(ByteFormat.string(app.supportBytes)) (\(Int((dataShare * 100).rounded()))%)")
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(app.supportBytes > 0 ? palette.amber : palette.inkTertiary)
                            }
                            Spacer()
                        }
                    }
                }

                Rectangle().fill(palette.hairline).frame(height: 1)

                HStack {
                    Text("Associated Library Files (\(app.supportArtifacts.count))")
                        .font(.system(size: 14.5, design: .serif))
                        .foregroundStyle(palette.inkPrimary)
                    Spacer()
                    Toggle("Include Selected in Uninstall", isOn: $includeSupportOnUninstall)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .font(.system(size: 11))
                        .foregroundStyle(palette.inkSecondary)
                        .tint(palette.sage)
                }

                if app.supportArtifacts.isEmpty {
                    Text("No extra caches, containers, preferences, or Application Support folders detected for this app.")
                        .font(.system(size: 12.5, design: .serif))
                        .italic()
                        .foregroundStyle(palette.inkTertiary)
                        .padding(.vertical, 20)
                } else {
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 0) {
                            ForEach(app.supportArtifacts) { art in
                                HStack(spacing: 10) {
                                    StudioCheckbox(
                                        state: (includeSupportOnUninstall && art.isSelected) ? .checked : .unchecked,
                                        palette: palette
                                    ) {
                                        vm.apps.toggleArtifactSelection(appID: app.id, artifactID: art.id)
                                    }

                                    VStack(alignment: .leading, spacing: 1.5) {
                                        Text(art.label)
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(palette.inkPrimary)
                                        Text(ByteFormat.abbreviateHome(art.path))
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundStyle(palette.inkTertiary)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                    }
                                    Spacer()
                                    Text(ByteFormat.string(art.sizeBytes))
                                        .font(.system(size: 11.5, design: .monospaced))
                                        .foregroundStyle(palette.inkSecondary)
                                    Button { vm.revealInFinder(art.path) } label: {
                                        Image(systemName: "folder")
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(palette.inkTertiary)
                                            .frame(width: 22, height: 22)
                                    }
                                    .buttonStyle(.plain)
                                    .help("Reveal in Finder")
                                }
                                .padding(.vertical, 8)
                                .studioLedgerRow(palette: palette)

                                Rectangle().fill(palette.hairline).frame(height: 0.75)
                            }
                        }
                    }
                }

                Spacer(minLength: 4)

                Rectangle().fill(palette.hairline).frame(height: 1)

                // Footer Action Bar
                HStack(spacing: 7) {
                    Button { vm.revealInFinder(app.path) } label: {
                        Label("Finder", systemImage: "folder")
                            .font(.system(size: 11, weight: .medium))
                            .lineLimit(1)
                            .foregroundStyle(palette.inkPrimary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(palette.hairlineStrong, lineWidth: 0.85))
                    }
                    .buttonStyle(StudioTactileButtonStyle())
                    .fixedSize()

                    Spacer(minLength: 4)

                    if app.isRunning && !app.isSystemProtected {
                        Button {
                            if vm.apps.quitRunningApp(app) {
                                vm.showBanner("Sent quit request to \(app.name)")
                                Task {
                                    try? await Task.sleep(for: .milliseconds(700))
                                    await vm.runAppsScan()
                                }
                            }
                        } label: {
                            Label("Quit", systemImage: "power")
                                .font(.system(size: 11, weight: .semibold))
                                .lineLimit(1)
                                .foregroundStyle(palette.amber)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 7)
                                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(palette.amber.opacity(0.55), lineWidth: 0.9))
                        }
                        .buttonStyle(StudioTactileButtonStyle())
                        .fixedSize()
                    }

                    if !app.selectedSupportArtifacts.isEmpty {
                        Button { appToResetData = app } label: {
                            Label("Reset Data", systemImage: "arrow.counterclockwise")
                                .font(.system(size: 11, weight: .medium))
                                .lineLimit(1)
                                .foregroundStyle(app.isRunning ? palette.inkTertiary : palette.inkPrimary)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 7)
                                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(palette.hairlineStrong, lineWidth: 0.85))
                        }
                        .buttonStyle(StudioTactileButtonStyle())
                        .fixedSize()
                        .disabled(app.isRunning)
                        .help(app.isRunning ? "Quit \(app.name) before resetting its Library data" : "Trash selected Library data while keeping \(app.name).app installed")
                    }

                    if app.isSystemProtected {
                        Text("Protected System App")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(palette.inkTertiary)
                    } else {
                        Button { appToUninstall = app } label: {
                            Label("Uninstall", systemImage: "trash")
                                .font(.system(size: 11, weight: .semibold))
                                .lineLimit(1)
                                .foregroundStyle(Color.white)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 7)
                                .background(
                                    RoundedRectangle(cornerRadius: 5)
                                        .fill(palette.terracotta.opacity(app.isRunning ? 0.35 : 0.94))
                                )
                        }
                        .buttonStyle(StudioTactileButtonStyle())
                        .fixedSize()
                        .disabled(app.isRunning)
                        .help(app.isRunning ? "Quit \(app.name) first before moving it to Trash" : "Move app & selected support files to Trash")
                    }
                }
            } else {
                Spacer()
                Text("Select an application to inspect its bundle, containers, and Library leftovers.")
                    .font(.system(size: 13.5, design: .serif))
                    .italic()
                    .foregroundStyle(palette.inkTertiary)
                    .frame(maxWidth: .infinity)
                Spacer()
            }
        }
        .padding(.horizontal, 26)
        .padding(.vertical, 20)
    }

    // MARK: - Orphaned Leftovers Ledger

    private var leftoversPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Orphaned App Leftovers")
                        .font(.system(size: 18, design: .serif))
                        .foregroundStyle(palette.inkPrimary)
                    Text("Third-party ~/Library data folders that no longer match any installed app")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.inkSecondary)
                }
                Spacer()
                if vm.apps.orphanedTotalBytes > 0 {
                    StudioStampBadge(text: "\(ByteFormat.string(vm.apps.orphanedTotalBytes)) DETECTED", tint: palette.amber)
                }
            }

            Rectangle().fill(palette.hairline).frame(height: 0.85)

            if vm.apps.orphanedLeftovers.isEmpty {
                Spacer()
                Text("No orphaned app leftovers detected in ~/Library.")
                    .font(.system(size: 13.5, design: .serif))
                    .italic()
                    .foregroundStyle(palette.inkTertiary)
                    .frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        ForEach(vm.apps.orphanedLeftovers) { item in
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(item.bundleID)
                                            .font(.system(size: 12.5, weight: .medium))
                                            .foregroundStyle(palette.inkPrimary)
                                            .lineLimit(1)
                                        StudioStampBadge(text: item.kind.uppercased(), tint: palette.slate)
                                    }
                                    Text(ByteFormat.abbreviateHome(item.path))
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(palette.inkTertiary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }

                                Spacer()

                                Text(ByteFormat.string(item.sizeBytes))
                                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                                    .foregroundStyle(palette.inkPrimary)

                                HStack(spacing: 4) {
                                    Button { vm.excludeFromScans(path: item.path, name: item.bundleID) } label: {
                                        Image(systemName: "eye.slash").font(.system(size: 10.5)).foregroundStyle(palette.inkTertiary).frame(width: 24, height: 24)
                                    }
                                    .buttonStyle(.plain)
                                    .help("Never Clean — exclude forever")
                                    Button { vm.revealInFinder(item.path) } label: {
                                        Image(systemName: "folder").font(.system(size: 10.5)).foregroundStyle(palette.inkTertiary).frame(width: 24, height: 24)
                                    }
                                    .buttonStyle(.plain)
                                    Button { leftoverToTrash = item } label: {
                                        Image(systemName: "trash").font(.system(size: 10.5)).foregroundStyle(palette.terracotta).frame(width: 24, height: 24)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 10)
                            .studioLedgerRow(palette: palette)

                            Rectangle().fill(palette.hairline).frame(height: 0.75)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Launch Agents Ledger

    private var launchAgentsPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("User Launch Agents")
                    .font(.system(size: 18, design: .serif))
                    .foregroundStyle(palette.inkPrimary)
                Text("Toggle or safely unload background startup items in ~/Library/LaunchAgents")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkSecondary)
            }

            Rectangle().fill(palette.hairline).frame(height: 0.85)

            if vm.apps.launchAgents.isEmpty {
                Spacer()
                Text("No user Launch Agents found — your login startup is completely clean.")
                    .font(.system(size: 13.5, design: .serif))
                    .italic()
                    .foregroundStyle(palette.inkTertiary)
                    .frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        ForEach(vm.apps.launchAgents) { agent in
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(agent.label)
                                            .font(.system(size: 12.5, weight: .medium))
                                            .foregroundStyle(agent.isDisabled ? palette.inkTertiary : palette.inkPrimary)
                                            .lineLimit(1)
                                        if agent.isDisabled {
                                            StudioStampBadge(text: "DISABLED", tint: palette.inkTertiary)
                                        } else if agent.isLoaded {
                                            StudioStampBadge(text: "LOADED", tint: palette.sage)
                                        }
                                        if agent.runAtLoad && !agent.isDisabled {
                                            StudioStampBadge(text: "RUNS AT LOGIN", tint: palette.amber)
                                        }
                                    }
                                    Text(agent.program)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(palette.inkTertiary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }

                                Spacer()

                                Toggle("", isOn: Binding(
                                    get: { !agent.isDisabled },
                                    set: { _ in Task { await vm.toggleLaunchAgent(agent) } }
                                ))
                                .labelsHidden()
                                .toggleStyle(.switch)
                                .controlSize(.small)
                                .tint(palette.sage)

                                Button { vm.revealInFinder(agent.path) } label: {
                                    Image(systemName: "folder").font(.system(size: 10.5)).foregroundStyle(palette.inkTertiary).frame(width: 24, height: 24)
                                }
                                .buttonStyle(.plain)

                                Button { agentToTrash = agent } label: {
                                    Image(systemName: "trash").font(.system(size: 10.5)).foregroundStyle(palette.terracotta).frame(width: 24, height: 24)
                                }
                                .buttonStyle(.plain)
                                .help("Unload & move Launch Agent to Trash…")
                            }
                            .padding(.vertical, 10)
                            .studioLedgerRow(palette: palette)

                            Rectangle().fill(palette.hairline).frame(height: 0.75)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
