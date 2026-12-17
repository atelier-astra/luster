import AppKit
import LusterCore
import SwiftUI

/// Installed Applications Uninstaller (with Bundle vs Library split bar, Reset App Data, & per-artifact selection),
/// Orphaned Leftovers, and Launch Agents controller.
struct AppsManagerView: View {
    let vm: LusterViewModel

    @State private var appToUninstall: InstalledAppItem?
    @State private var appToResetData: InstalledAppItem?
    @State private var leftoverToTrash: OrphanedLeftoverItem?
    @State private var agentToTrash: LaunchAgentItem?
    @State private var includeSupportOnUninstall = true
    @State private var copiedBundleID: String?
    @FocusState private var isSearchFocused: Bool
    @Namespace private var subTabNamespace

    private var theme: LusterThemeID { vm.prefs.themeID }

    var body: some View {
        VStack(spacing: 12) {
            // Sub-Tab Selector (Sliding Pill) + Search Bar + Sort Picker
            HStack(spacing: 10) {
                HStack(spacing: 3) {
                    subTabPill("Applications (\(vm.apps.installedApps.count))", index: 0)
                    subTabPill("Leftovers (\(vm.apps.orphanedLeftovers.count))", index: 1)
                    subTabPill("Launch Agents (\(vm.apps.launchAgents.count))", index: 2)
                }
                .padding(3)
                .liquidGlass(in: Capsule(), tint: theme.accent, fillOpacity: 0.18)

                if vm.apps.appsSubTab == 0 {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 11.5))
                            .foregroundStyle(Color.white.opacity(0.45))
                        TextField("Filter applications… (⌘F)", text: Bindable(vm.apps).searchQuery)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12))
                            .foregroundStyle(Color.white)
                            .focused($isSearchFocused)
                        if !vm.apps.searchQuery.isEmpty {
                            Button {
                                vm.apps.searchQuery = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(Color.white.opacity(0.45))
                            }
                            .buttonStyle(.plain)
                            .help("Clear search")
                        }
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .frame(maxWidth: 230)
                    .liquidGlass(in: Capsule(), tint: .white, fillOpacity: 0.12)

                    Menu {
                        ForEach(AppSortMode.allCases) { mode in
                            Button {
                                vm.apps.sortMode = mode
                            } label: {
                                if vm.apps.sortMode == mode {
                                    Label(mode.title, systemImage: "checkmark")
                                } else {
                                    Text(mode.title)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.up.arrow.down")
                                .font(.system(size: 10))
                            Text(vm.apps.sortMode.title)
                                .font(.system(size: 11, weight: .medium))
                        }
                        .foregroundStyle(Color.white.opacity(0.82))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .liquidGlass(in: Capsule(), tint: .white, fillOpacity: 0.12)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }

                Spacer()

                Button {
                    Task { await vm.runAppsScan() }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 10.5))
                        Text(vm.apps.isScanning ? "Scanning…" : "Refresh")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(Color.white.opacity(0.85))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .liquidGlass(in: Capsule(), tint: theme.accent, fillOpacity: 0.16)
                }
                .buttonStyle(LusterTactileButtonStyle())
                .disabled(vm.apps.isScanning)
            }

            if vm.apps.isScanning && !vm.apps.hasScanned {
                Spacer()
                VStack(spacing: 10) {
                    ProgressView()
                    Text("Indexing installed applications, containers & leftovers…")
                        .font(.system(size: 13, design: .serif))
                        .italic()
                        .foregroundStyle(Color.white.opacity(0.6))
                }
                Spacer()
            } else if vm.apps.appsSubTab == 0 {
                HStack(spacing: 14) {
                    appListPanel
                        .frame(width: 344)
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
                Text("\(app.name).app will stay installed, while \(ByteFormat.count(app.selectedSupportArtifacts.count, singular: "selected Library folder/file")) (\(ByteFormat.string(app.selectedSupportBytes))) will be moved to Trash with instant Undo.")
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

    private func subTabPill(_ title: String, index: Int) -> some View {
        let active = vm.apps.appsSubTab == index
        return Button {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                vm.apps.appsSubTab = index
            }
        } label: {
            Text(title)
                .font(.system(size: 11.5, weight: active ? .semibold : .regular))
                .foregroundStyle(active ? Color.white : Color.white.opacity(0.55))
                .padding(.horizontal, 11)
                .padding(.vertical, 5.5)
                .background {
                    if active {
                        Capsule()
                            .fill(theme.accent.opacity(0.24))
                            .overlay(Capsule().strokeBorder(theme.accent.opacity(0.35), lineWidth: 0.65))
                            .matchedGeometryEffect(id: "apps-subtab-pill", in: subTabNamespace)
                    }
                }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Installed Applications Panel

    private var appListPanel: some View {
        ScrollView {
            LazyVStack(spacing: 6) {
                ForEach(vm.apps.filteredApps) { app in
                    let selected = vm.apps.selectedApp?.id == app.id
                    Button {
                        vm.apps.selectedAppID = app.id
                    } label: {
                        HStack(spacing: 10) {
                            Image(nsImage: vm.apps.icon(for: app.path))
                                .resizable()
                                .frame(width: 28, height: 28)

                            VStack(alignment: .leading, spacing: 1.5) {
                                HStack(spacing: 5) {
                                    Text(app.name)
                                        .font(.system(size: 12.5, weight: .medium))
                                        .foregroundStyle(Color.white.opacity(0.94))
                                        .lineLimit(1)
                                    if app.isRunning {
                                        Circle()
                                            .fill(LusterSemantic.emerald)
                                            .frame(width: 5.5, height: 5.5)
                                            .help("Currently running")
                                    }
                                }
                                Text(appSubtitle(app))
                                    .font(.system(size: 10))
                                    .foregroundStyle(Color.white.opacity(0.45))
                                    .lineLimit(1)
                            }

                            Spacer()

                            Text(ByteFormat.string(app.totalBytes))
                                .font(.system(size: 11.5, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(selected ? theme.accent : Color.white.opacity(0.75))
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 8)
                        .glassRowSurface(cornerRadius: 12, isHighlighted: selected, accent: theme.accent)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.trailing, 4)
        }
        .padding(14)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), tint: theme.accent, fillOpacity: 0.20, elevated: true)
    }

    private func appSubtitle(_ app: InstalledAppItem) -> String {
        let supportText = ByteFormat.count(app.supportArtifacts.count, singular: "support file")
        if app.version.isEmpty {
            return "\(app.parentLocation) · \(supportText)"
        }
        return "v\(app.version) · \(supportText)"
    }

    private var appDetailPanel: some View {
        VStack(alignment: .leading, spacing: 13) {
            if let app = vm.apps.selectedApp {
                HStack(spacing: 14) {
                    Image(nsImage: vm.apps.icon(for: app.path))
                        .resizable()
                        .frame(width: 52, height: 52)
                        .shadow(color: Color.black.opacity(0.35), radius: 8, y: 3)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 7) {
                            Text(app.name)
                                .font(.system(size: 20, design: .serif))
                                .foregroundStyle(Color.white)
                                .lineLimit(1)
                            if app.isRunning {
                                badge("RUNNING", color: LusterSemantic.emerald)
                            }
                            if app.isAppleBundle && !app.isSystemProtected {
                                badge("APPLE", color: LusterSemantic.sky)
                            }
                        }
                        HStack(spacing: 6) {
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
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundStyle(copiedBundleID == app.bundleID ? LusterSemantic.emerald : Color.white.opacity(0.54))
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                        Image(systemName: copiedBundleID == app.bundleID ? "checkmark" : "doc.on.doc")
                                            .font(.system(size: 8.5))
                                            .foregroundStyle(copiedBundleID == app.bundleID ? LusterSemantic.emerald : Color.white.opacity(0.38))
                                    }
                                }
                                .buttonStyle(.plain)
                                .help("Click to copy bundle identifier")
                            }
                            if !app.version.isEmpty {
                                Text("· v\(app.version)")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(Color.white.opacity(0.45))
                                    .fixedSize()
                            }
                            if let mod = app.lastModified {
                                Text("· \(mod.formatted(date: .abbreviated, time: .omitted))")
                                    .font(.system(size: 10))
                                    .foregroundStyle(Color.white.opacity(0.40))
                                    .fixedSize()
                            }
                        }
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(ByteFormat.string(app.totalBytes))
                            .font(.system(size: 21, weight: .ultraLight))
                            .monospacedDigit()
                            .foregroundStyle(theme.accent)
                        Text(app.parentLocation)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(Color.white.opacity(0.44))
                    }
                }

                // Bundle vs. Library Data Visual Storage Split Bar
                if app.totalBytes > 0 {
                    let bundleShare = Double(app.bundleSizeBytes) / Double(max(1, app.totalBytes))
                    let dataShare = Double(app.supportBytes) / Double(max(1, app.totalBytes))

                    VStack(alignment: .leading, spacing: 6) {
                        GeometryReader { g in
                            let w = max(1, g.size.width)
                            HStack(spacing: app.supportBytes > 0 ? 2.5 : 0) {
                                Capsule()
                                    .fill(theme.accent)
                                    .frame(width: max(6, w * CGFloat(bundleShare)))
                                if app.supportBytes > 0 {
                                    Capsule()
                                        .fill(LusterSemantic.amber)
                                        .frame(width: max(6, w * CGFloat(dataShare) - 2.5))
                                }
                            }
                        }
                        .frame(height: 5.5)

                        HStack(spacing: 14) {
                            HStack(spacing: 5) {
                                Circle().fill(theme.accent).frame(width: 6, height: 6)
                                Text("App Bundle \(ByteFormat.string(app.bundleSizeBytes)) (\(Int((bundleShare * 100).rounded()))%)")
                                    .font(.system(size: 10))
                                    .monospacedDigit()
                                    .foregroundStyle(Color.white.opacity(0.62))
                            }
                            HStack(spacing: 5) {
                                Circle().fill(LusterSemantic.amber).frame(width: 6, height: 6)
                                Text("Library Data \(ByteFormat.string(app.supportBytes)) (\(Int((dataShare * 100).rounded()))%)")
                                    .font(.system(size: 10))
                                    .monospacedDigit()
                                    .foregroundStyle(app.supportBytes > 0 ? LusterSemantic.amber : Color.white.opacity(0.42))
                            }
                            Spacer()
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.white.opacity(0.035))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 0.7))
                    )
                }

                HStack {
                    Text("Associated Library Files (\(app.supportArtifacts.count))")
                        .font(.system(size: 13.5, design: .serif))
                        .foregroundStyle(Color.white)
                    Spacer()
                    Toggle("Include Selected in Uninstall", isOn: $includeSupportOnUninstall)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(0.70))
                        .tint(theme.accent)
                }

                if app.supportArtifacts.isEmpty {
                    Text("No extra caches, containers, preferences, or Application Support folders detected for this app.")
                        .font(.system(size: 12, design: .serif))
                        .italic()
                        .foregroundStyle(Color.white.opacity(0.46))
                        .padding(.vertical, 20)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(app.supportArtifacts) { art in
                                HStack(spacing: 10) {
                                    Button {
                                        vm.apps.toggleArtifactSelection(appID: app.id, artifactID: art.id)
                                    } label: {
                                        Image(systemName: art.isSelected ? "checkmark.square.fill" : "square")
                                            .font(.system(size: 13))
                                            .foregroundStyle(
                                                includeSupportOnUninstall && art.isSelected
                                                    ? theme.accent
                                                    : Color.white.opacity(0.28)
                                            )
                                    }
                                    .buttonStyle(.plain)

                                    Image(systemName: "doc.badge.gearshape")
                                        .font(.system(size: 12))
                                        .foregroundStyle(LusterSemantic.amber)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(art.label)
                                            .font(.system(size: 11.5, weight: .medium))
                                            .foregroundStyle(Color.white.opacity(0.90))
                                        Text(ByteFormat.abbreviateHome(art.path))
                                            .font(.system(size: 9.5, design: .monospaced))
                                            .foregroundStyle(Color.white.opacity(0.40))
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                    }
                                    Spacer()
                                    Text(ByteFormat.string(art.sizeBytes))
                                        .font(.system(size: 11, weight: .semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(Color.white.opacity(0.78))
                                    Button {
                                        vm.revealInFinder(art.path)
                                    } label: {
                                        Image(systemName: "folder")
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(Color.white.opacity(0.55))
                                            .frame(width: 22, height: 22)
                                            .background(Circle().fill(Color.white.opacity(0.06)))
                                    }
                                    .buttonStyle(.plain)
                                    .help("Reveal in Finder")
                                }
                                .padding(.horizontal, 11)
                                .padding(.vertical, 7.5)
                                .background(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .fill(Color.white.opacity(0.04))
                                )
                            }
                        }
                    }
                }

                Spacer(minLength: 4)

                // Footer Action Bar: Reveal + Quit App + Reset Data (Keep App) + Clean Uninstall
                HStack(spacing: 8) {
                    Button {
                        vm.revealInFinder(app.path)
                    } label: {
                        Label("Finder", systemImage: "folder")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.86))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .liquidGlass(in: Capsule(), tint: .white, fillOpacity: 0.14)
                    }
                    .buttonStyle(LusterTactileButtonStyle())

                    Spacer()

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
                            Label("Quit App", systemImage: "power")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(LusterSemantic.amber)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .liquidGlass(in: Capsule(), tint: LusterSemantic.amber, fillOpacity: 0.18)
                        }
                        .buttonStyle(LusterTactileButtonStyle())
                    }

                    if !app.selectedSupportArtifacts.isEmpty {
                        Button {
                            appToResetData = app
                        } label: {
                            Label("Reset Data", systemImage: "arrow.counterclockwise")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(app.isRunning ? 0.40 : 0.90))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .liquidGlass(in: Capsule(), tint: LusterSemantic.amber, fillOpacity: 0.16)
                        }
                        .buttonStyle(LusterTactileButtonStyle())
                        .disabled(app.isRunning)
                        .help(app.isRunning ? "Quit \(app.name) before resetting its Library data" : "Trash selected Library data while keeping \(app.name).app installed")
                    }

                    if app.isSystemProtected {
                        Text("Protected System App")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.45))
                    } else {
                        Button {
                            appToUninstall = app
                        } label: {
                            Label("Uninstall to Trash", systemImage: "trash")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(Color.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(
                                    Capsule()
                                        .fill(LusterSemantic.coral.opacity(app.isRunning ? 0.35 : 0.88))
                                )
                        }
                        .buttonStyle(LusterTactileButtonStyle())
                        .disabled(app.isRunning)
                        .help(app.isRunning ? "Quit \(app.name) first before moving it to Trash" : "Move app & selected support files to Trash")
                    }
                }
            } else {
                Spacer()
                Text("Select an application to inspect its bundle, containers, and Library leftovers.")
                    .font(.system(size: 13, design: .serif))
                    .italic()
                    .foregroundStyle(Color.white.opacity(0.5))
                    .frame(maxWidth: .infinity)
                Spacer()
            }
        }
        .padding(20)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), tint: theme.secondaryAccent, fillOpacity: 0.20, elevated: true)
    }

    // MARK: - Orphaned Leftovers Panel

    private var leftoversPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Orphaned App Leftovers")
                        .font(.system(size: 16, design: .serif))
                        .foregroundStyle(Color.white)
                    Text("Third-party ~/Library data folders that no longer match any installed app")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(0.48))
                }
                Spacer()
                if vm.apps.orphanedTotalBytes > 0 {
                    Text(ByteFormat.string(vm.apps.orphanedTotalBytes) + " detected")
                        .font(.system(size: 11.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(LusterSemantic.amber)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(LusterSemantic.amber.opacity(0.14)))
                }
            }

            if vm.apps.orphanedLeftovers.isEmpty {
                Spacer()
                Text("No orphaned app leftovers detected in ~/Library.")
                    .font(.system(size: 13, design: .serif))
                    .italic()
                    .foregroundStyle(Color.white.opacity(0.55))
                    .frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 7) {
                        ForEach(vm.apps.orphanedLeftovers) { item in
                            HStack(spacing: 12) {
                                Image(systemName: "tray.and.arrow.down")
                                    .font(.system(size: 14))
                                    .foregroundStyle(LusterSemantic.amber)
                                    .frame(width: 28, height: 28)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(LusterSemantic.amber.opacity(0.14)))

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(item.bundleID)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(Color.white.opacity(0.92))
                                            .lineLimit(1)
                                        badge(item.kind.uppercased(), color: LusterSemantic.sky)
                                    }
                                    Text(ByteFormat.abbreviateHome(item.path))
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(Color.white.opacity(0.42))
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }

                                Spacer()

                                Text(ByteFormat.string(item.sizeBytes))
                                    .font(.system(size: 12, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(Color.white.opacity(0.86))

                                Button {
                                    vm.excludeFromScans(path: item.path, name: item.bundleID)
                                } label: {
                                    Image(systemName: "eye.slash")
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(Color.white.opacity(0.55))
                                        .frame(width: 26, height: 26)
                                        .background(Circle().fill(Color.white.opacity(0.06)))
                                }
                                .buttonStyle(.plain)
                                .help("Never Clean — exclude from leftovers scan")

                                Button {
                                    vm.revealInFinder(item.path)
                                } label: {
                                    Image(systemName: "folder")
                                        .font(.system(size: 11))
                                        .foregroundStyle(Color.white.opacity(0.65))
                                        .frame(width: 26, height: 26)
                                        .background(Circle().fill(Color.white.opacity(0.07)))
                                }
                                .buttonStyle(.plain)
                                .help("Reveal in Finder")

                                Button {
                                    leftoverToTrash = item
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 11))
                                        .foregroundStyle(LusterSemantic.coral)
                                        .frame(width: 26, height: 26)
                                        .background(Circle().fill(LusterSemantic.coral.opacity(0.14)))
                                }
                                .buttonStyle(.plain)
                                .help("Move leftover to Trash…")
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .glassRowSurface(cornerRadius: 13, accent: LusterSemantic.amber)
                        }
                    }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), tint: theme.secondaryAccent, fillOpacity: 0.20, elevated: true)
    }

    // MARK: - Launch Agents Panel

    private var launchAgentsPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("User Launch Agents")
                        .font(.system(size: 16, design: .serif))
                        .foregroundStyle(Color.white)
                    Text("Toggle or safely unload background startup items in ~/Library/LaunchAgents")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(0.48))
                }
                Spacer()
            }

            if vm.apps.launchAgents.isEmpty {
                Spacer()
                Text("No user Launch Agents found — your login startup is completely clean.")
                    .font(.system(size: 13, design: .serif))
                    .italic()
                    .foregroundStyle(Color.white.opacity(0.55))
                    .frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 7) {
                        ForEach(vm.apps.launchAgents) { agent in
                            HStack(spacing: 12) {
                                Image(systemName: agent.isDisabled ? "pause.circle" : (agent.runAtLoad ? "bolt.circle.fill" : "clock.circle"))
                                    .font(.system(size: 16))
                                    .foregroundStyle(agent.isDisabled ? Color.white.opacity(0.32) : (agent.runAtLoad ? LusterSemantic.amber : theme.accent))

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(agent.label)
                                            .font(.system(size: 12.5, weight: .semibold))
                                            .foregroundStyle(Color.white.opacity(agent.isDisabled ? 0.50 : 0.92))
                                            .lineLimit(1)
                                        if agent.isDisabled {
                                            badge("DISABLED", color: Color.white.opacity(0.55))
                                        } else if agent.isLoaded {
                                            badge("LOADED", color: LusterSemantic.emerald)
                                        }
                                        if agent.runAtLoad && !agent.isDisabled {
                                            badge("RUNS AT LOGIN", color: LusterSemantic.amber)
                                        }
                                    }
                                    Text(agent.program)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(Color.white.opacity(0.45))
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }

                                Spacer()

                                Toggle("", isOn: Binding(
                                    get: { !agent.isDisabled },
                                    set: { _ in
                                        Task { await vm.toggleLaunchAgent(agent) }
                                    }
                                ))
                                .labelsHidden()
                                .toggleStyle(.switch)
                                .controlSize(.small)
                                .tint(theme.accent)
                                .help(agent.isDisabled ? "Enable & load Launch Agent" : "Disable & unload Launch Agent")

                                Button {
                                    vm.revealInFinder(agent.path)
                                } label: {
                                    Image(systemName: "folder")
                                        .font(.system(size: 11))
                                        .foregroundStyle(Color.white.opacity(0.65))
                                        .frame(width: 26, height: 26)
                                        .background(Circle().fill(Color.white.opacity(0.07)))
                                }
                                .buttonStyle(.plain)
                                .help("Reveal plist in Finder")

                                Button {
                                    agentToTrash = agent
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 11))
                                        .foregroundStyle(LusterSemantic.coral)
                                        .frame(width: 26, height: 26)
                                        .background(Circle().fill(LusterSemantic.coral.opacity(0.14)))
                                }
                                .buttonStyle(.plain)
                                .help("Unload & move Launch Agent plist to Trash…")
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .glassRowSurface(cornerRadius: 13, accent: theme.accent)
                        }
                    }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), tint: theme.accent, fillOpacity: 0.20, elevated: true)
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 8.5, weight: .bold))
            .tracking(0.8)
            .foregroundStyle(color)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.16)))
    }
}
