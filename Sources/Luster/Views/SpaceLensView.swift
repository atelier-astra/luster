import LusterCore
import SwiftUI

/// Space Lens in Paper & Blackboard style: clean editorial header, architectural paper-cut / chalk-block
/// Squarified Treemap, flat hairline-ruled Storage Map, Large Files (>50 MB) ledger, and Exact SHA-256 Duplicates.
struct SpaceLensView: View {
    let vm: LusterViewModel
    let palette: StudioPalette

    @State private var nodeToTrash: SpaceNode?
    @State private var confirmTrashDuplicates = false
    @State private var hoveredTile: TreemapTile?
    @State private var filterText: String = ""
    @State private var treemapSettled: Bool = true
    @State private var tileRevealStart: Date? = nil
    @State private var revealCleanupTask: Task<Void, Never>? = nil
    @FocusState private var isListFocused: Bool

    private var filteredNodes: [SpaceNode] {
        let q = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return vm.spaceLens.nodes }
        return vm.spaceLens.nodes.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        VStack(spacing: 0) {
            topHeaderBar
                .padding(.horizontal, 28)
                .padding(.top, 24)
                .padding(.bottom, 14)

            Rectangle().fill(palette.hairline).frame(height: 1)

            if vm.spaceLens.displayMode == .duplicates {
                duplicatesStudioView
            } else {
                HStack(spacing: 0) {
                    if vm.spaceLens.displayMode == .treemap {
                        treemapPanel
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        folderBreakdownPanel
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }

                    Rectangle().fill(palette.hairline).frame(width: 1)

                    largeFilesPanel
                        .frame(width: 320)
                        .frame(maxHeight: .infinity)
                }
            }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($isListFocused)
        .onKeyPress(.upArrow) {
            guard vm.spaceLens.displayMode != .duplicates else { return .ignored }
            vm.spaceLens.selectAdjacentNode(delta: -1)
            return .handled
        }
        .onKeyPress(.downArrow) {
            guard vm.spaceLens.displayMode != .duplicates else { return .ignored }
            vm.spaceLens.selectAdjacentNode(delta: 1)
            return .handled
        }
        .onKeyPress(.return) {
            guard vm.spaceLens.displayMode != .duplicates,
                  let node = vm.spaceLens.selectedNode,
                  node.isDirectory
            else { return .ignored }
            Task { await vm.scanSpaceLens(at: URL(fileURLWithPath: node.path, isDirectory: true), pushStack: true) }
            return .handled
        }
        .onKeyPress(.space) {
            guard vm.spaceLens.displayMode != .duplicates,
                  let node = vm.spaceLens.selectedNode,
                  !node.isDirectory
            else { return .ignored }
            QuickLookCoordinator.shared.preview(path: node.path)
            return .handled
        }
        .onKeyPress(characters: .init(charactersIn: "\u{7F}")) { press in
            guard press.modifiers.contains(.command),
                  vm.spaceLens.displayMode != .duplicates,
                  let node = vm.spaceLens.selectedNode,
                  canTrash(node)
            else { return .ignored }
            nodeToTrash = node
            return .handled
        }
        .onChange(of: vm.spaceLens.currentURL) { _, _ in
            filterText = ""
            hoveredTile = nil
            triggerTreemapMosaicReveal()
        }
        .onChange(of: vm.spaceLens.isScanning) { wasScanning, isNowScanning in
            if wasScanning && !isNowScanning {
                triggerTreemapMosaicReveal()
            }
        }
        .onChange(of: vm.spaceLens.displayMode) { _, newMode in
            if newMode == .treemap {
                triggerTreemapMosaicReveal()
            }
        }
        .onAppear {
            if !vm.spaceLens.hasScanned && !vm.spaceLens.isScanning {
                Task { await vm.scanSpaceLens(at: vm.spaceLens.currentURL, pushStack: false) }
            }
        }
        .alert("Move \(nodeToTrash?.name ?? "Item") to Trash?", isPresented: Binding(
            get: { nodeToTrash != nil },
            set: { if !$0 { nodeToTrash = nil } }
        )) {
            Button("Cancel", role: .cancel) { nodeToTrash = nil }
            Button("Move to Trash", role: .destructive) {
                if let node = nodeToTrash {
                    nodeToTrash = nil
                    Task { await vm.trashSpaceNode(node) }
                }
            }
        } message: {
            if let node = nodeToTrash {
                Text("\(node.name) (\(ByteFormat.string(node.sizeBytes, approximate: node.isApproximate))) at \(ByteFormat.abbreviateHome(node.path)) will be moved to Trash.")
            }
        }
        .alert("Move Selected Duplicates to Trash?", isPresented: $confirmTrashDuplicates) {
            Button("Cancel", role: .cancel) {}
            Button("Move to Trash", role: .destructive) {
                Task { await vm.trashSelectedDuplicates() }
            }
        } message: {
            let count = vm.spaceLens.duplicatesSelectedFiles.count
            let bytes = vm.spaceLens.duplicatesSelectedBytes
            Text("\(ByteFormat.count(count, singular: "duplicate copy")) totaling \(ByteFormat.string(bytes)) will be safely moved to Trash (you can Undo immediately).")
        }
    }

    // MARK: - Breadcrumbs

    private struct Breadcrumb: Identifiable {
        let id: String
        let title: String
        let url: URL
    }

    private func breadcrumbs(for target: URL) -> [Breadcrumb] {
        let normalized = target.standardizedFileURL
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL

        var crumbs: [Breadcrumb] = []
        if normalized.path == home.path || normalized.path.hasPrefix(home.path + "/") {
            crumbs.append(Breadcrumb(id: home.path, title: "Home", url: home))
            if normalized.path != home.path {
                let rel = String(normalized.path.dropFirst(home.path.count + 1))
                var running = home
                for comp in rel.split(separator: "/") {
                    running = running.appendingPathComponent(String(comp), isDirectory: true)
                    crumbs.append(Breadcrumb(id: running.path, title: String(comp), url: running))
                }
            }
        } else {
            var running = URL(fileURLWithPath: "/", isDirectory: true)
            crumbs.append(Breadcrumb(id: "/", title: "Macintosh HD", url: running))
            for comp in normalized.path.split(separator: "/") {
                running = running.appendingPathComponent(String(comp), isDirectory: true)
                crumbs.append(Breadcrumb(id: running.path, title: String(comp), url: running))
            }
        }
        return crumbs.count > 4 ? Array(crumbs.suffix(4)) : crumbs
    }

    // MARK: - Top Header Bar

    private var topHeaderBar: some View {
        let activeURL = vm.spaceLens.displayMode == .duplicates ? vm.spaceLens.duplicateRootURL : vm.spaceLens.currentURL
        let crumbs = breadcrumbs(for: activeURL)

        let modeBinding = Binding<SpaceLensDisplayMode>(
            get: { vm.spaceLens.displayMode },
            set: { newMode in
                vm.spaceLens.displayMode = newMode
                if newMode == .duplicates && !vm.spaceLens.hasScannedDuplicates && !vm.spaceLens.isScanningDuplicates {
                    Task { await vm.spaceLens.scanDuplicates() }
                }
            }
        )

        return HStack(alignment: .center, spacing: 10) {
            if vm.spaceLens.displayMode != .duplicates && (!vm.spaceLens.backStack.isEmpty || !vm.spaceLens.forwardStack.isEmpty) {
                HStack(spacing: 0) {
                    Button { Task { await vm.navigateSpaceLensBack() } } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(vm.spaceLens.backStack.isEmpty ? palette.inkTertiary : palette.inkPrimary)
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                    .disabled(vm.spaceLens.backStack.isEmpty)
                    .help("Back (⌘[)")

                    Rectangle().fill(palette.hairline).frame(width: 0.75, height: 14)

                    Button { Task { await vm.navigateSpaceLensForward() } } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(vm.spaceLens.forwardStack.isEmpty ? palette.inkTertiary : palette.inkPrimary)
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                    .disabled(vm.spaceLens.forwardStack.isEmpty)
                    .help("Forward (⌘])")
                }
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(palette.hairlineStrong, lineWidth: 0.8))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(vm.spaceLens.displayMode == .duplicates ? "Duplicate Finder" : "Space Lens")
                    .font(.system(size: 26, design: .serif))
                    .foregroundStyle(palette.inkPrimary)

                HStack(spacing: 4) {
                    ForEach(Array(crumbs.enumerated()), id: \.element.id) { idx, crumb in
                        let isLast = idx == crumbs.count - 1
                        if idx > 0 {
                            Text("/")
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(palette.inkTertiary)
                        }
                        Button {
                            guard !isLast else { return }
                            if vm.spaceLens.displayMode == .duplicates {
                                Task { await vm.spaceLens.scanDuplicates(at: crumb.url) }
                            } else {
                                Task { await vm.scanSpaceLens(at: crumb.url, pushStack: true) }
                            }
                        } label: {
                            Text(crumb.title)
                                .font(.system(size: 11, weight: isLast ? .medium : .regular, design: .monospaced))
                                .foregroundStyle(isLast ? palette.inkPrimary : palette.inkSecondary)
                                .lineLimit(1)
                        }
                        .buttonStyle(.plain)
                        .disabled(isLast)
                    }
                    Text("/")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(palette.inkTertiary)
                }
            }

            Spacer(minLength: 8)

            StudioSegmentedControl(
                items: SpaceLensDisplayMode.allCases,
                selection: modeBinding,
                title: \.title,
                palette: palette
            )

            if vm.spaceLens.displayMode != .duplicates {
                Button { Task { await vm.toggleSpaceLensHidden() } } label: {
                    Image(systemName: vm.prefs.showHiddenInSpaceLens ? "eye" : "eye.slash")
                        .font(.system(size: 11.5))
                        .foregroundStyle(vm.prefs.showHiddenInSpaceLens ? palette.inkPrimary : palette.inkSecondary)
                        .frame(width: 28, height: 27)
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(palette.hairlineStrong, lineWidth: 0.85))
                }
                .buttonStyle(StudioTactileButtonStyle())
                .help(vm.prefs.showHiddenInSpaceLens ? "Dotfiles visible (click to hide)" : "Show hidden dotfiles")
            }

            Button { vm.chooseSpaceLensFolder() } label: {
                Label("Folder", systemImage: "folder")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 10)
                    .frame(height: 27)
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(palette.hairlineStrong, lineWidth: 0.85))
            }
            .buttonStyle(StudioTactileButtonStyle())

            Button {
                Task {
                    if vm.spaceLens.displayMode == .duplicates {
                        await vm.spaceLens.scanDuplicates()
                    } else {
                        await vm.scanSpaceLens(at: vm.spaceLens.currentURL, pushStack: false, forceRefresh: true)
                    }
                }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkPrimary)
                    .frame(width: 28, height: 27)
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(palette.hairlineStrong, lineWidth: 0.85))
            }
            .buttonStyle(StudioTactileButtonStyle())
            .help("Force fresh scan from disk")
        }
    }

    // MARK: - Root Scope Bar & Mapped Disk Context

    private func canTrash(_ node: SpaceNode) -> Bool {
        !SystemScanner.isProtectedRootPath(node.path)
    }

    private var isAtHomeRoot: Bool {
        let homePath = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
        return vm.spaceLens.currentURL.standardizedFileURL.path == homePath
    }

    private var isAtSystemRoot: Bool {
        vm.spaceLens.currentURL.standardizedFileURL.path == "/"
    }

    private var isInsideHome: Bool {
        let homePath = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
        let cur = vm.spaceLens.currentURL.standardizedFileURL.path
        return cur == homePath || cur.hasPrefix(homePath + "/")
    }

    private var rootScopeSwitcher: some View {
        let homeURL = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL
        let rootURL = URL(fileURLWithPath: "/", isDirectory: true)
        let scopes: [(String, URL, Bool)] = [
            ("Home", homeURL, isInsideHome),
            ("Macintosh HD", rootURL, !isInsideHome)
        ]

        return HStack(spacing: 0) {
            ForEach(Array(scopes.enumerated()), id: \.element.0) { idx, scope in
                Button {
                    guard vm.spaceLens.currentURL.standardizedFileURL.path != scope.1.path else { return }
                    Task { await vm.scanSpaceLens(at: scope.1, pushStack: true) }
                } label: {
                    Text(scope.0)
                        .font(.system(size: 10.5, weight: scope.2 ? .semibold : .regular))
                        .foregroundStyle(scope.2 ? palette.ctaInk : palette.inkSecondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(scope.2 ? palette.ctaFill : Color.clear)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if idx < scopes.count - 1 {
                    Rectangle()
                        .fill(palette.hairlineStrong)
                        .frame(width: 0.75)
                }
            }
        }
        .background(palette.surfaceElevated.opacity(0.65))
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .strokeBorder(palette.hairlineStrong, lineWidth: 0.8)
        )
        .fixedSize(horizontal: true, vertical: true)
    }

    @ViewBuilder
    private var mappedStatusContext: some View {
        let usedBytes = vm.telemetry.storage.usedBytes
        let mappedBytes = vm.spaceLens.totalBytes
        let gapBytes = max(0, usedBytes - mappedBytes)

        if !vm.prefs.showHiddenInSpaceLens {
            Button {
                Task { await vm.toggleSpaceLensHidden() }
            } label: {
                Text("Dotfiles hidden · Show")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(palette.amber)
                    .lineLimit(1)
            }
            .buttonStyle(.plain)
            .help("Hidden folders like .android, .ollama, .cache, and .local are currently excluded")
        } else if !vm.spaceLens.isScanning && mappedBytes > 0 && isAtHomeRoot && gapBytes > 5_000_000_000 {
            Button {
                Task { await vm.scanSpaceLens(at: URL(fileURLWithPath: "/", isDirectory: true), pushStack: true) }
            } label: {
                Text("~\(ByteFormat.string(gapBytes)) outside Home · View Macintosh HD")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }
            .buttonStyle(.plain)
            .help("Your SSD has \(ByteFormat.string(usedBytes)) used total. Click to inspect /Applications, /Library, /opt, and /System.")
        } else if !vm.spaceLens.isScanning && mappedBytes > 0 && isAtSystemRoot && gapBytes > 5_000_000_000 {
            let suffix = vm.cleanup.hasFullDiskAccess
                ? "in APFS snapshots, VM swap & system"
                : "in system, VM swap & restricted folders"
            Text("~\(ByteFormat.string(gapBytes)) \(suffix)")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
                .help("Total SSD used: \(ByteFormat.string(usedBytes)). Unmapped space includes macOS APFS system volumes (VM/Preboot/Recovery), local snapshots, and root-protected paths.")
        }
    }

    // MARK: - Architectural Paper-Cut / Chalk-Block Treemap

    private var treemapPanel: some View {
        let hasApprox = vm.spaceLens.nodes.contains(where: \.isApproximate)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                rootScopeSwitcher
                if vm.spaceLens.isScanning {
                    StudioOrbIndicator(kind: .scanning, palette: palette, size: 16, enabled: vm.prefs.subtleMotionEnabled)
                }
                Text(vm.spaceLens.totalBytes > 0 ? "\(ByteFormat.string(vm.spaceLens.totalBytes, approximate: hasApprox)) mapped" : "Mapping…")
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.inkSecondary)
                    .studioNumericRoll(value: vm.spaceLens.totalBytes, enabled: vm.prefs.subtleMotionEnabled)
                    .lineLimit(1)
                Spacer(minLength: 6)
                mappedStatusContext
            }

            if vm.spaceLens.isScanning && vm.spaceLens.nodes.isEmpty {
                scanningPlaceholder("Computing spatial storage map…")
            } else if vm.spaceLens.nodes.isEmpty {
                emptyPlaceholder("No readable items in this folder.")
            } else {
                GeometryReader { geo in
                    let tiles = TreemapLayout.layout(
                        nodes: vm.spaceLens.nodes,
                        in: CGRect(origin: .zero, size: geo.size),
                        maxTiles: 16
                    )
                    ZStack(alignment: .topLeading) {
                        ForEach(Array(tiles.enumerated()), id: \.element.id) { idx, tile in
                            treemapTileView(tile, index: idx)
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                }

                // Quiet hairline hover inspector bar
                HStack(spacing: 8) {
                    if let tile = hoveredTile {
                        let share = vm.spaceLens.totalBytes > 0 ? (Double(tile.sizeBytes) / Double(vm.spaceLens.totalBytes)) * 100.0 : 0
                        Rectangle()
                            .fill(tile.isOther ? palette.inkTertiary : palette.treemapFill(index: tile.colorIndex))
                            .frame(width: 8, height: 8)
                            .overlay(Rectangle().strokeBorder(palette.hairlineStrong, lineWidth: 0.6))
                        Text(tile.label)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                        Text(ByteFormat.string(tile.sizeBytes, approximate: tile.node?.isApproximate ?? false))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(palette.inkSecondary)
                        Text(String(format: "(%.1f%%)", share))
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(palette.inkTertiary)
                        Spacer()
                        Text(tile.node?.isDirectory == true ? "Click to open folder" : (tile.node != nil ? "Click for Quick Look" : "Click to view all in List"))
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(palette.inkTertiary)
                    } else {
                        Text("Hover to inspect · Click folder to open · Right-click for actions")
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.inkTertiary)
                            .lineLimit(1)
                        Spacer()
                    }
                }
                .padding(.top, 4)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 18)
    }

    @ViewBuilder
    private func treemapTileView(_ tile: TreemapTile, index: Int) -> some View {
        let insetRect = tile.rect.insetBy(dx: 3, dy: 3)
        if insetRect.width > 4 && insetRect.height > 4 {
            let fill = tile.isOther ? palette.surfaceSubtle : palette.treemapFill(index: tile.colorIndex)
            let hovered = hoveredTile?.id == tile.id
            let motion = vm.prefs.subtleMotionEnabled
            let settledScale: CGFloat = (!motion || treemapSettled) ? (hovered ? 1.006 : 1.0) : 0.968
            let settledOpacity: Double = (!motion || treemapSettled) ? 1.0 : 0.0
            let staggerDelay = min(0.16, Double(index) * 0.013)

            Button {
                if let node = tile.node {
                    vm.spaceLens.selectedNodeID = node.id
                    isListFocused = true
                    if node.isDirectory {
                        Task { await vm.scanSpaceLens(at: URL(fileURLWithPath: node.path, isDirectory: true), pushStack: true) }
                    } else {
                        QuickLookCoordinator.shared.preview(path: node.path)
                    }
                } else if tile.isOther {
                    vm.spaceLens.displayMode = .list
                }
            } label: {
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(fill)
                        .overlay {
                            StudioTileMosaicOverlay(
                                seed: index + tile.colorIndex * 13,
                                isActiveScanning: vm.spaceLens.isScanning,
                                revealStart: tileRevealStart,
                                revealDuration: 0.44,
                                staggerDelay: min(0.18, Double(index) * 0.022),
                                palette: palette,
                                enabled: vm.prefs.subtleMotionEnabled
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(
                                    hovered ? palette.inkPrimary : palette.treemapBorder(index: tile.colorIndex),
                                    lineWidth: hovered ? 1.4 : 0.8
                                )
                        )

                    if insetRect.width > 58 && insetRect.height > 34 {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                Text(tile.label)
                                    .font(.system(size: insetRect.width > 120 ? 12.5 : 10.5, weight: .semibold))
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1)
                                Spacer(minLength: 2)
                                if hovered && insetRect.width > 74 {
                                    Image(systemName: tile.node?.isDirectory == true ? "chevron.right" : (tile.isOther ? "list.bullet" : "eye"))
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundStyle(palette.inkPrimary.opacity(0.75))
                                }
                            }
                            Text(ByteFormat.string(tile.sizeBytes, approximate: tile.node?.isApproximate ?? false))
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(palette.inkPrimary.opacity(0.68))
                                .lineLimit(1)
                        }
                        .padding(9)
                    }
                }
                .frame(width: insetRect.width, height: insetRect.height)
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .scaleEffect(settledScale)
                .opacity(settledOpacity)
                .animation(
                    motion ? .spring(response: 0.24, dampingFraction: 0.86).delay(treemapSettled ? staggerDelay : 0) : nil,
                    value: treemapSettled
                )
            }
            .buttonStyle(.plain)
            .frame(width: insetRect.width, height: insetRect.height)
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .help("\(tile.label) · \(ByteFormat.string(tile.sizeBytes))")
            .onHover { isHover in
                withAnimation(.easeOut(duration: 0.12)) {
                    hoveredTile = isHover ? tile : (hoveredTile?.id == tile.id ? nil : hoveredTile)
                }
            }
            .contextMenu {
                if let node = tile.node {
                    if node.isDirectory {
                        Button("Open Folder in Space Lens") {
                            Task { await vm.scanSpaceLens(at: URL(fileURLWithPath: node.path, isDirectory: true), pushStack: true) }
                        }
                    } else {
                        Button("Quick Look Preview") { QuickLookCoordinator.shared.preview(path: node.path) }
                    }
                    Button("Reveal in Finder") { vm.revealInFinder(node.path) }
                    if canTrash(node) {
                        Divider()
                        Button("Move to Trash…", role: .destructive) { nodeToTrash = node }
                    }
                } else if tile.isOther {
                    Button("View All Remaining Items in List") {
                        vm.spaceLens.displayMode = .list
                    }
                }
            }
            .offset(x: insetRect.minX, y: insetRect.minY)
            .zIndex(hovered ? 2 : 0)
        }
    }

    // MARK: - List View Panel (Flat Hairline-Ruled Storage Map)

    private var folderBreakdownPanel: some View {
        let hasApprox = vm.spaceLens.nodes.contains(where: \.isApproximate)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                rootScopeSwitcher
                if vm.spaceLens.isScanning {
                    StudioOrbIndicator(kind: .scanning, palette: palette, size: 16, enabled: vm.prefs.subtleMotionEnabled)
                }
                Text(vm.spaceLens.totalBytes > 0 ? "\(ByteFormat.string(vm.spaceLens.totalBytes, approximate: hasApprox)) mapped" : "Proportional Storage Map")
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.inkSecondary)
                    .studioNumericRoll(value: vm.spaceLens.totalBytes, enabled: vm.prefs.subtleMotionEnabled)
                    .lineLimit(1)

                Spacer(minLength: 6)

                if vm.spaceLens.nodes.count > 8 {
                    HStack(spacing: 5) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 9.5))
                            .foregroundStyle(palette.inkTertiary)
                        TextField("Filter…", text: $filterText)
                            .textFieldStyle(.plain)
                            .focusEffectDisabled()
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkPrimary)
                        if !filterText.isEmpty {
                            Button { filterText = "" } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9))
                                    .foregroundStyle(palette.inkTertiary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .frame(width: 140)
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(palette.hairlineStrong, lineWidth: 0.8))
                } else {
                    mappedStatusContext
                }
            }

            // Proportional drafting bar
            if !vm.spaceLens.nodes.isEmpty && vm.spaceLens.totalBytes > 0 {
                let top = Array(vm.spaceLens.nodes.prefix(6))
                let denom = Double(max(1, vm.spaceLens.totalBytes))
                let segs = top.enumerated().map { idx, n in
                    DraftingRulerMeter.Segment(
                        id: n.id.uuidString,
                        fraction: Double(n.sizeBytes) / denom,
                        color: palette.barAccent(index: idx)
                    )
                }
                DraftingRulerMeter(segments: segs, palette: palette, isScanning: false, tickCount: 44)
                    .padding(.bottom, 4)
            }

            Rectangle().fill(palette.hairline).frame(height: 0.85)

            if vm.spaceLens.isScanning && vm.spaceLens.nodes.isEmpty {
                scanningPlaceholder("Mapping directory sizes…")
            } else if filteredNodes.isEmpty {
                emptyPlaceholder(filterText.isEmpty ? "No readable files found in this folder." : "No items matching \"\(filterText)\".")
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(filteredNodes.enumerated()), id: \.element.id) { idx, node in
                            spaceNodeRow(node, idx: idx)
                            Rectangle().fill(palette.hairline).frame(height: 0.75)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 18)
    }

    private func spaceNodeRow(_ node: SpaceNode, idx: Int) -> some View {
        let share = vm.spaceLens.totalBytes > 0 ? Double(node.sizeBytes) / Double(vm.spaceLens.totalBytes) : 0
        let accent = palette.barAccent(index: idx)
        let isSelected = vm.spaceLens.selectedNodeID == node.id
        let iconSpec = FileTypeIcon.symbol(for: node.path, isDirectory: node.isDirectory, palette: palette)

        return HStack(spacing: 10) {
            Button {
                vm.spaceLens.selectedNodeID = node.id
                isListFocused = true
                if node.isDirectory {
                    Task { await vm.scanSpaceLens(at: URL(fileURLWithPath: node.path, isDirectory: true), pushStack: true) }
                } else {
                    QuickLookCoordinator.shared.preview(path: node.path)
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: iconSpec.icon)
                        .font(.system(size: 12.5))
                        .foregroundStyle(iconSpec.tint)
                        .frame(width: 18)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(node.name)
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                            Spacer()
                            Text(ByteFormat.string(node.sizeBytes, approximate: node.isApproximate))
                                .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(palette.inkPrimary)
                            Text(String(format: "%.0f%%", share * 100))
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(palette.inkTertiary)
                                .frame(width: 34, alignment: .trailing)
                        }

                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Rectangle().fill(palette.hairline)
                                Rectangle()
                                    .fill(accent)
                                    .frame(width: max(3, g.size.width * CGFloat(share)))
                            }
                        }
                        .frame(height: 3)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(spacing: 3) {
                if !node.isDirectory {
                    Button { QuickLookCoordinator.shared.preview(path: node.path) } label: {
                        Image(systemName: "eye").font(.system(size: 10.5)).foregroundStyle(palette.inkTertiary).frame(width: 22, height: 22)
                    }
                    .buttonStyle(.plain)
                    .help("Quick Look (Space)")
                }
                Button { vm.revealInFinder(node.path) } label: {
                    Image(systemName: "folder").font(.system(size: 10.5)).foregroundStyle(palette.inkTertiary).frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .help("Reveal in Finder")
                if canTrash(node) {
                    Button { nodeToTrash = node } label: {
                        Image(systemName: "trash").font(.system(size: 10.5)).foregroundStyle(palette.terracotta).frame(width: 22, height: 22)
                    }
                    .buttonStyle(.plain)
                    .help("Move to Trash… (⌘⌫)")
                }
            }
        }
        .padding(.vertical, 9)
        .padding(.horizontal, 6)
        .studioLedgerRow(palette: palette, isSelected: isSelected)
    }

    // MARK: - Right Column: Ruled Large Files (>50 MB) Ledger

    private var largeFilesPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Large Files (>50 MB)")
                    .font(.system(size: 15, design: .serif))
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                Text("\(vm.spaceLens.largeFiles.count)")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.inkSecondary)
            }

            Rectangle().fill(palette.hairline).frame(height: 0.85)

            if vm.spaceLens.largeFiles.isEmpty && !vm.spaceLens.isScanning {
                emptyPlaceholder("No individual files over 50 MB in this folder.")
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        ForEach(vm.spaceLens.largeFiles) { file in
                            largeFileRow(file)
                            Rectangle().fill(palette.hairline).frame(height: 0.75)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
    }

    private func largeFileRow(_ file: SpaceNode) -> some View {
        let iconSpec = FileTypeIcon.symbol(for: file.path, isDirectory: false, palette: palette)

        return HStack(spacing: 9) {
            Image(systemName: iconSpec.icon)
                .font(.system(size: 13))
                .foregroundStyle(iconSpec.tint)
                .frame(width: 18)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(file.name)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                if let rel = file.relativeParent {
                    Text(rel)
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .help(ByteFormat.abbreviateHome(file.path))

            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 3) {
                Text(ByteFormat.string(file.sizeBytes))
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                HStack(spacing: 6) {
                    Button { QuickLookCoordinator.shared.preview(path: file.path) } label: {
                        Image(systemName: "eye").font(.system(size: 9.5)).foregroundStyle(palette.inkTertiary)
                    }
                    .buttonStyle(.plain)
                    Button { vm.revealInFinder(file.path) } label: {
                        Image(systemName: "folder").font(.system(size: 9.5)).foregroundStyle(palette.inkTertiary)
                    }
                    .buttonStyle(.plain)
                    if canTrash(file) {
                        Button { nodeToTrash = file } label: {
                            Image(systemName: "trash").font(.system(size: 9.5)).foregroundStyle(palette.terracotta)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.vertical, 8.5)
        .studioLedgerRow(palette: palette)
    }

    // MARK: - Exact Duplicate File Finder Ledger

    private var duplicatesStudioView: some View {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let quickFolders: [(String, URL)] = [
            ("Downloads", home.appendingPathComponent("Downloads", isDirectory: true)),
            ("Documents", home.appendingPathComponent("Documents", isDirectory: true)),
            ("Desktop", home.appendingPathComponent("Desktop", isDirectory: true)),
            ("Home", home)
        ]
        let selectedCount = vm.spaceLens.duplicatesSelectedFiles.count
        let selectedBytes = vm.spaceLens.duplicatesSelectedBytes

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                HStack(spacing: 0) {
                    ForEach(Array(quickFolders.enumerated()), id: \.element.0) { idx, pair in
                        let active = vm.spaceLens.duplicateRootURL.standardizedFileURL.path == pair.1.standardizedFileURL.path
                        Button {
                            Task { await vm.spaceLens.scanDuplicates(at: pair.1) }
                        } label: {
                            Text(pair.0)
                                .font(.system(size: 11, weight: active ? .semibold : .regular))
                                .foregroundStyle(active ? palette.ctaInk : palette.inkSecondary)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 5)
                                .background(active ? palette.ctaFill : Color.clear)
                        }
                        .buttonStyle(.plain)
                        if idx < quickFolders.count - 1 {
                            Rectangle().fill(palette.hairlineStrong).frame(width: 0.75)
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(palette.hairlineStrong, lineWidth: 0.85))
                .fixedSize(horizontal: true, vertical: true)

                Spacer()

                HStack(spacing: 0) {
                    presetTab("Keep Oldest", active: vm.spaceLens.keepOldestDuplicates) {
                        vm.spaceLens.applyDuplicatePreset(keepOldest: true)
                    }
                    Rectangle().fill(palette.hairlineStrong).frame(width: 0.75)
                    presetTab("Keep Newest", active: !vm.spaceLens.keepOldestDuplicates) {
                        vm.spaceLens.applyDuplicatePreset(keepOldest: false)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(palette.hairlineStrong, lineWidth: 0.85))
                .fixedSize(horizontal: true, vertical: true)

                Button {
                    confirmTrashDuplicates = true
                } label: {
                    Text(selectedCount > 0 ? "Trash \(ByteFormat.string(selectedBytes))" : "Nothing Selected")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(selectedCount > 0 ? palette.ctaInk : palette.inkTertiary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 5)
                                .fill(selectedCount > 0 ? palette.ctaFill : palette.surfaceSubtle)
                        )
                }
                .buttonStyle(StudioTactileButtonStyle())
                .disabled(selectedCount == 0 || vm.spaceLens.isScanningDuplicates)
            }

            if vm.spaceLens.isScanningDuplicates {
                scanningPlaceholder("Verifying exact SHA-256 duplicates (>1 MB)…")
            } else if vm.spaceLens.duplicateGroups.isEmpty {
                emptyPlaceholder("No exact duplicate files over 1 MB found in \(vm.spaceLens.duplicateRootURL.lastPathComponent).")
            } else {
                HStack {
                    Text("\(ByteFormat.count(vm.spaceLens.duplicateGroups.count, singular: "duplicate set")) · \(ByteFormat.string(vm.spaceLens.duplicatesTotalReclaimableBytes)) reclaimable")
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.amber)
                    Spacer()
                    Text("Verified with parallel CryptoKit SHA-256 · Hardlinks ignored")
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkTertiary)
                }

                Rectangle().fill(palette.hairline).frame(height: 0.85)

                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        ForEach(vm.spaceLens.duplicateGroups) { group in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(group.sampleName)
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundStyle(palette.inkPrimary)
                                        .lineLimit(1)
                                    Text("\(group.files.count) identical copies · \(ByteFormat.string(group.fileSizeBytes)) each")
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(palette.inkSecondary)
                                    Spacer()
                                    Text("Save \(ByteFormat.string(group.reclaimableBytes))")
                                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(palette.sage)
                                }
                                .padding(.top, 10)
                                .padding(.bottom, 4)

                                ForEach(group.files) { file in
                                    HStack(spacing: 10) {
                                        StudioCheckbox(state: file.isSelected ? .checked : .unchecked, palette: palette) {
                                            vm.spaceLens.toggleDuplicateFile(groupID: group.id, fileID: file.id)
                                        }
                                        VStack(alignment: .leading, spacing: 1) {
                                            HStack(spacing: 6) {
                                                Text(file.name)
                                                    .font(.system(size: 11.5, weight: .medium))
                                                    .foregroundStyle(palette.inkPrimary)
                                                    .lineLimit(1)
                                                if !file.isSelected {
                                                    StudioStampBadge(text: "KEEP", tint: palette.sage)
                                                }
                                            }
                                            Text(file.relativeParent)
                                                .font(.system(size: 9.5, design: .monospaced))
                                                .foregroundStyle(palette.inkTertiary)
                                                .lineLimit(1)
                                                .truncationMode(.middle)
                                        }
                                        Spacer()
                                        if let date = file.modifiedAt {
                                            Text(date.formatted(date: .abbreviated, time: .omitted))
                                                .font(.system(size: 10, design: .monospaced))
                                                .foregroundStyle(palette.inkTertiary)
                                        }
                                        Button { QuickLookCoordinator.shared.preview(path: file.path) } label: {
                                            Image(systemName: "eye").font(.system(size: 10.5)).foregroundStyle(palette.inkTertiary).frame(width: 22, height: 22)
                                        }
                                        .buttonStyle(.plain)
                                        Button { vm.revealInFinder(file.path) } label: {
                                            Image(systemName: "folder").font(.system(size: 10.5)).foregroundStyle(palette.inkTertiary).frame(width: 22, height: 22)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(.vertical, 4)
                                }
                            }
                            .padding(.bottom, 8)
                            Rectangle().fill(palette.hairline).frame(height: 0.85)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func presetTab(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10.5, weight: active ? .semibold : .regular))
                .foregroundStyle(active ? palette.ctaInk : palette.inkSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(active ? palette.ctaFill : Color.clear)
        }
        .buttonStyle(.plain)
    }

    private func scanningPlaceholder(_ text: String) -> some View {
        StudioMosaicLoader(
            statusText: text,
            orbKind: .scanning,
            palette: palette,
            enabled: vm.prefs.subtleMotionEnabled,
            cellSize: 18
        )
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func triggerTreemapMosaicReveal() {
        guard vm.prefs.subtleMotionEnabled else {
            tileRevealStart = nil
            treemapSettled = true
            return
        }
        treemapSettled = false
        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
            treemapSettled = true
        }
        let start = Date()
        tileRevealStart = start
        revealCleanupTask?.cancel()
        revealCleanupTask = Task { @MainActor in
            // Unmount TimelineView cleanly once every staggered tile has finished dissolving (0% idle CPU)
            try? await Task.sleep(for: .milliseconds(720))
            guard !Task.isCancelled else { return }
            if tileRevealStart == start {
                tileRevealStart = nil
            }
        }
    }

    private func emptyPlaceholder(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13, design: .serif))
            .italic()
            .foregroundStyle(palette.inkTertiary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
