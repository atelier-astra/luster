import LusterCore
import SwiftUI

/// Interactive Storage Map (List & Squarified Liquid Glass Treemap), Clickable Breadcrumbs,
/// Treemap Hover Inspector, File-Type Icons, Quick Look Previews, & Exact Duplicate Finder.
struct SpaceLensView: View {
    let vm: LusterViewModel

    @State private var nodeToTrash: SpaceNode?
    @State private var confirmTrashDuplicates = false
    @State private var hoveredTile: TreemapTile?
    @State private var filterText: String = ""
    @FocusState private var isListFocused: Bool
    @Namespace private var modePillNamespace

    private var theme: LusterThemeID { vm.prefs.themeID }

    private let palette: [Color] = [
        Color(red: 63.0 / 255.0, green: 242.0 / 255.0, blue: 1.0),
        Color(red: 1.0, green: 180.0 / 255.0, blue: 94.0 / 255.0),
        Color(red: 0.65, green: 0.56, blue: 1.0),
        Color(red: 0.34, green: 0.88, blue: 0.68),
        Color(red: 1.0, green: 0.48, blue: 0.68),
        Color(red: 0.48, green: 0.74, blue: 1.0)
    ]

    private var filteredNodes: [SpaceNode] {
        let q = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return vm.spaceLens.nodes }
        return vm.spaceLens.nodes.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        VStack(spacing: 12) {
            topToolbar

            if vm.spaceLens.displayMode == .duplicates {
                duplicatesStudioView
            } else {
                HStack(spacing: 14) {
                    if vm.spaceLens.displayMode == .treemap {
                        treemapPanel
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        folderBreakdownPanel
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }

                    largeFilesPanel
                        .frame(width: 332)
                        .frame(maxHeight: .infinity)
                }
            }
        }
        .focusable()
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
                  let node = vm.spaceLens.selectedNode
            else { return .ignored }
            nodeToTrash = node
            return .handled
        }
        .onChange(of: vm.spaceLens.currentURL) { _, _ in
            filterText = ""
            hoveredTile = nil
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

    // MARK: - Clickable Breadcrumb Builder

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

        if crumbs.count > 4 {
            return Array(crumbs.suffix(4))
        }
        return crumbs
    }

    // MARK: - Top Toolbar with Clickable Breadcrumbs & Sliding Mode Switcher

    private var topToolbar: some View {
        let activeURL = vm.spaceLens.displayMode == .duplicates ? vm.spaceLens.duplicateRootURL : vm.spaceLens.currentURL
        let crumbs = breadcrumbs(for: activeURL)

        return HStack(spacing: 8) {
            if vm.spaceLens.displayMode != .duplicates && (!vm.spaceLens.backStack.isEmpty || !vm.spaceLens.forwardStack.isEmpty) {
                HStack(spacing: 3) {
                    Button {
                        Task { await vm.navigateSpaceLensBack() }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(vm.spaceLens.backStack.isEmpty ? Color.white.opacity(0.28) : Color.white.opacity(0.92))
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                    .disabled(vm.spaceLens.backStack.isEmpty)
                    .help("Back (⌘[)")

                    Button {
                        Task { await vm.navigateSpaceLensForward() }
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(vm.spaceLens.forwardStack.isEmpty ? Color.white.opacity(0.28) : Color.white.opacity(0.92))
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                    .disabled(vm.spaceLens.forwardStack.isEmpty)
                    .help("Forward (⌘])")
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
                .liquidGlass(in: Capsule(), tint: theme.accent, fillOpacity: 0.16)
            }

            // Clickable Breadcrumb Trail
            VStack(alignment: .leading, spacing: 2) {
                Text(vm.spaceLens.displayMode == .duplicates ? "Duplicate Finder" : "Space Lens")
                    .font(.system(size: 15, design: .serif))
                    .foregroundStyle(Color.white)
                HStack(spacing: 4) {
                    ForEach(Array(crumbs.enumerated()), id: \.element.id) { idx, crumb in
                        let isLast = idx == crumbs.count - 1
                        if idx > 0 {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.32))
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
                                .font(.system(size: 10.5, weight: isLast ? .semibold : .regular))
                                .foregroundStyle(isLast ? theme.accent : Color.white.opacity(0.58))
                                .lineLimit(1)
                        }
                        .buttonStyle(.plain)
                        .disabled(isLast)
                    }
                }
            }

            Spacer(minLength: 6)

            // Sliding Glass Mode Switcher: List | Treemap | Duplicates
            HStack(spacing: 2) {
                ForEach(SpaceLensDisplayMode.allCases) { mode in
                    let active = vm.spaceLens.displayMode == mode
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                            vm.spaceLens.displayMode = mode
                        }
                        if mode == .duplicates && !vm.spaceLens.hasScannedDuplicates && !vm.spaceLens.isScanningDuplicates {
                            Task { await vm.spaceLens.scanDuplicates() }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: mode.icon)
                                .font(.system(size: 10, weight: .medium))
                            Text(mode.title)
                                .font(.system(size: 11, weight: active ? .semibold : .regular))
                        }
                        .foregroundStyle(active ? Color.white : Color.white.opacity(0.55))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background {
                            if active {
                                Capsule()
                                    .fill(theme.accent.opacity(0.24))
                                    .overlay(Capsule().strokeBorder(theme.accent.opacity(0.35), lineWidth: 0.65))
                                    .matchedGeometryEffect(id: "spacelens-mode-pill", in: modePillNamespace)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2.5)
            .liquidGlass(in: Capsule(), tint: theme.accent, fillOpacity: 0.16)

            if vm.spaceLens.displayMode != .duplicates {
                Button {
                    Task { await vm.toggleSpaceLensHidden() }
                } label: {
                    Image(systemName: vm.prefs.showHiddenInSpaceLens ? "eye" : "eye.slash")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(vm.prefs.showHiddenInSpaceLens ? theme.accent : Color.white.opacity(0.65))
                        .frame(width: 28, height: 28)
                        .liquidGlass(
                            in: Circle(),
                            tint: vm.prefs.showHiddenInSpaceLens ? theme.accent : .white,
                            fillOpacity: vm.prefs.showHiddenInSpaceLens ? 0.20 : 0.12
                        )
                }
                .buttonStyle(LusterTactileButtonStyle())
                .help(vm.prefs.showHiddenInSpaceLens ? "Dotfiles visible (click to hide)" : "Show hidden dotfiles (~/Library is always shown in Home)")
            }

            Button {
                vm.chooseSpaceLensFolder()
            } label: {
                Label("Folder", systemImage: "folder.badge.plus")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.88))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .liquidGlass(in: Capsule(), tint: .white, fillOpacity: 0.14)
            }
            .buttonStyle(LusterTactileButtonStyle())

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
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.85))
                    .frame(width: 28, height: 28)
                    .liquidGlass(in: Circle(), tint: theme.accent, fillOpacity: 0.16)
            }
            .buttonStyle(LusterTactileButtonStyle())
            .help("Force fresh scan from disk")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous), tint: theme.accent, fillOpacity: 0.22, elevated: true)
    }

    // MARK: - Normalized Ribbon

    private struct RibbonSegment: Identifiable {
        let id: String
        let label: String
        let bytes: Int64
        let color: Color
        let node: SpaceNode?
    }

    private var ribbonSegments: [RibbonSegment] {
        let total = vm.spaceLens.totalBytes
        guard total > 0, !vm.spaceLens.nodes.isEmpty else { return [] }
        let top = Array(vm.spaceLens.nodes.prefix(7))
        var segs: [RibbonSegment] = top.enumerated().map { idx, node in
            RibbonSegment(
                id: node.id.uuidString,
                label: node.name,
                bytes: node.sizeBytes,
                color: palette[idx % palette.count].opacity(0.84),
                node: node
            )
        }
        let topSum = top.reduce(Int64(0)) { $0 + $1.sizeBytes }
        let otherBytes = max(0, total - topSum)
        if otherBytes > 0 {
            segs.append(
                RibbonSegment(
                    id: "other-tail",
                    label: "Other (\(vm.spaceLens.nodes.count - top.count) items)",
                    bytes: otherBytes,
                    color: Color.white.opacity(0.24),
                    node: nil
                )
            )
        }
        return segs
    }

    // MARK: - List View Panel

    private var folderBreakdownPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("Proportional Storage Map")
                    .font(.system(size: 14.5, design: .serif))
                    .foregroundStyle(Color.white)
                if vm.spaceLens.totalBytes > 0 {
                    HStack(spacing: 5) {
                        if vm.spaceLens.isScanning {
                            ProgressView().controlSize(.mini)
                        }
                        Text(ByteFormat.string(vm.spaceLens.totalBytes))
                            .font(.system(size: 10.5, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(theme.accent)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(theme.accent.opacity(0.14)))
                }
                Spacer()
                if vm.spaceLens.nodes.count > 8 {
                    HStack(spacing: 5) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 9.5))
                            .foregroundStyle(Color.white.opacity(0.45))
                        TextField("Filter…", text: $filterText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 10.5))
                            .foregroundStyle(Color.white)
                        if !filterText.isEmpty {
                            Button { filterText = "" } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(Color.white.opacity(0.45))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .frame(width: 132)
                    .liquidGlass(in: Capsule(), tint: .white, fillOpacity: 0.10)
                }
            }

            let segments = ribbonSegments
            if !segments.isEmpty && vm.spaceLens.totalBytes > 0 {
                GeometryReader { geo in
                    let gap: CGFloat = 2.5
                    let totalGaps = gap * CGFloat(max(0, segments.count - 1))
                    let usableWidth = max(1, geo.size.width - totalGaps)
                    let segTotal = Double(max(1, segments.reduce(0) { $0 + $1.bytes }))

                    HStack(spacing: gap) {
                        ForEach(segments) { seg in
                            let w = max(6, usableWidth * CGFloat(Double(seg.bytes) / segTotal))
                            Button {
                                if let node = seg.node, node.isDirectory {
                                    Task { await vm.scanSpaceLens(at: URL(fileURLWithPath: node.path, isDirectory: true), pushStack: true) }
                                }
                            } label: {
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(seg.color)
                                    .frame(width: w, height: 12)
                            }
                            .buttonStyle(.plain)
                            .disabled(seg.node?.isDirectory != true)
                            .help("\(seg.label): \(ByteFormat.string(seg.bytes))")
                        }
                    }
                    .frame(width: geo.size.width, alignment: .leading)
                    .clipped()
                }
                .frame(height: 12)
                .padding(.bottom, 2)
            }

            if vm.spaceLens.isScanning && vm.spaceLens.nodes.isEmpty {
                scanningPlaceholder("Mapping directory sizes…")
            } else if filteredNodes.isEmpty {
                emptyPlaceholder(filterText.isEmpty ? "No readable files found in this folder." : "No items matching \"\(filterText)\".")
            } else {
                ScrollView {
                    LazyVStack(spacing: 7) {
                        ForEach(Array(filteredNodes.enumerated()), id: \.element.id) { idx, node in
                            let share = vm.spaceLens.totalBytes > 0 ? Double(node.sizeBytes) / Double(vm.spaceLens.totalBytes) : 0
                            let col = palette[idx % palette.count]
                            let isSelected = vm.spaceLens.selectedNodeID == node.id
                            let iconSpec = FileTypeIcon.symbol(for: node.path, isDirectory: node.isDirectory)

                            HStack(spacing: 10) {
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
                                            .font(.system(size: 13))
                                            .foregroundStyle(iconSpec.tint ?? col)
                                            .frame(width: 24)

                                        VStack(alignment: .leading, spacing: 4) {
                                            HStack {
                                                Text(node.name)
                                                    .font(.system(size: 12.5, weight: .medium))
                                                    .foregroundStyle(Color.white.opacity(0.92))
                                                    .lineLimit(1)
                                                Spacer()
                                                Text(ByteFormat.string(node.sizeBytes, approximate: node.isApproximate))
                                                    .font(.system(size: 12, weight: .semibold))
                                                    .monospacedDigit()
                                                    .foregroundStyle(Color.white)
                                                Text(String(format: "%.0f%%", share * 100))
                                                    .font(.system(size: 10.5))
                                                    .monospacedDigit()
                                                    .foregroundStyle(col)
                                                    .frame(width: 34, alignment: .trailing)
                                            }

                                            GeometryReader { g in
                                                ZStack(alignment: .leading) {
                                                    Capsule().fill(Color.white.opacity(0.08))
                                                    Capsule()
                                                        .fill(LinearGradient(colors: [col.opacity(0.75), col], startPoint: .leading, endPoint: .trailing))
                                                        .frame(width: max(4, g.size.width * CGFloat(share)))
                                                }
                                            }
                                            .frame(height: 4.5)
                                        }
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if !node.isDirectory {
                                    Button {
                                        QuickLookCoordinator.shared.preview(path: node.path)
                                    } label: {
                                        Image(systemName: "eye")
                                            .font(.system(size: 10.5))
                                            .foregroundStyle(Color.white.opacity(0.62))
                                            .frame(width: 24, height: 24)
                                            .background(Circle().fill(Color.white.opacity(0.06)))
                                    }
                                    .buttonStyle(.plain)
                                    .help("Quick Look Preview (Space)")
                                }

                                Button {
                                    vm.revealInFinder(node.path)
                                } label: {
                                    Image(systemName: "folder")
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(Color.white.opacity(0.60))
                                        .frame(width: 24, height: 24)
                                        .background(Circle().fill(Color.white.opacity(0.06)))
                                }
                                .buttonStyle(.plain)
                                .help("Reveal in Finder")

                                Button {
                                    nodeToTrash = node
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 10))
                                        .foregroundStyle(LusterSemantic.coral)
                                        .frame(width: 24, height: 24)
                                        .background(Circle().fill(LusterSemantic.coral.opacity(0.14)))
                                }
                                .buttonStyle(.plain)
                                .help("Move to Trash… (⌘⌫)")
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8.5)
                            .glassRowSurface(cornerRadius: 13, isHighlighted: isSelected, accent: col)
                        }
                    }
                    .padding(.trailing, 4)
                }
            }
        }
        .padding(18)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), tint: theme.accent, fillOpacity: 0.20, elevated: true)
    }

    // MARK: - Squarified Liquid Glass Treemap + Hover Inspector Bar

    private var treemapPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Liquid Glass Treemap")
                    .font(.system(size: 14.5, design: .serif))
                    .foregroundStyle(Color.white)
                Spacer()
                if vm.spaceLens.totalBytes > 0 {
                    Text(ByteFormat.string(vm.spaceLens.totalBytes) + " mapped")
                        .font(.system(size: 10.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(theme.accent)
                }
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
                        ForEach(tiles) { tile in
                            let insetRect = tile.rect.insetBy(dx: 2.5, dy: 2.5)
                            if insetRect.width > 4 && insetRect.height > 4 {
                                let tileColor = tile.isOther ? Color.white.opacity(0.45) : palette[tile.colorIndex % palette.count]
                                let hovered = hoveredTile?.id == tile.id
                                let iconSpec: (icon: String, tint: Color?) = tile.node.map {
                                    FileTypeIcon.symbol(for: $0.path, isDirectory: $0.isDirectory)
                                } ?? ("ellipsis.circle", nil)

                                Button {
                                    if let node = tile.node {
                                        if node.isDirectory {
                                            Task { await vm.scanSpaceLens(at: URL(fileURLWithPath: node.path, isDirectory: true), pushStack: true) }
                                        } else {
                                            QuickLookCoordinator.shared.preview(path: node.path)
                                        }
                                    }
                                } label: {
                                    ZStack(alignment: .topLeading) {
                                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            .fill(
                                                LinearGradient(
                                                    colors: [
                                                        tileColor.opacity(hovered ? 0.36 : 0.22),
                                                        tileColor.opacity(hovered ? 0.18 : 0.08)
                                                    ],
                                                    startPoint: .topLeading,
                                                    endPoint: .bottomTrailing
                                                )
                                            )
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                                    .strokeBorder(tileColor.opacity(hovered ? 0.88 : 0.36), lineWidth: hovered ? 1.3 : 0.8)
                                            )

                                        if insetRect.width > 64 && insetRect.height > 36 {
                                            VStack(alignment: .leading, spacing: 2) {
                                                HStack(spacing: 4) {
                                                    Image(systemName: iconSpec.icon)
                                                        .font(.system(size: 10))
                                                        .foregroundStyle(tileColor)
                                                    Text(tile.label)
                                                        .font(.system(size: insetRect.width > 120 ? 12 : 10.5, weight: .semibold))
                                                        .foregroundStyle(Color.white.opacity(0.95))
                                                        .lineLimit(1)
                                                }
                                                Text(ByteFormat.string(tile.sizeBytes, approximate: tile.node?.isApproximate ?? false))
                                                    .font(.system(size: 10.5, weight: .medium))
                                                    .monospacedDigit()
                                                    .foregroundStyle(Color.white.opacity(0.72))
                                                    .lineLimit(1)
                                            }
                                            .padding(8)
                                        } else if insetRect.width > 26 && insetRect.height > 22 {
                                            Image(systemName: iconSpec.icon)
                                                .font(.system(size: 10))
                                                .foregroundStyle(tileColor.opacity(0.85))
                                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                        }
                                    }
                                    .frame(width: insetRect.width, height: insetRect.height)
                                }
                                .buttonStyle(.plain)
                                .position(x: insetRect.midX, y: insetRect.midY)
                                .help("\(tile.label) · \(ByteFormat.string(tile.sizeBytes))")
                                .onHover { isHover in
                                    withAnimation(.easeOut(duration: 0.14)) {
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
                                            Button("Quick Look Preview") {
                                                QuickLookCoordinator.shared.preview(path: node.path)
                                            }
                                        }
                                        Button("Reveal in Finder") {
                                            vm.revealInFinder(node.path)
                                        }
                                        Divider()
                                        Button("Move to Trash…", role: .destructive) {
                                            nodeToTrash = node
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Live Hover Inspector Footer Bar (makes even small corner tiles immediately legible!)
                HStack(spacing: 8) {
                    if let tile = hoveredTile {
                        let share = vm.spaceLens.totalBytes > 0 ? (Double(tile.sizeBytes) / Double(vm.spaceLens.totalBytes)) * 100.0 : 0
                        let tileColor = tile.isOther ? Color.white.opacity(0.6) : palette[tile.colorIndex % palette.count]
                        Circle().fill(tileColor).frame(width: 7, height: 7)
                        Text(tile.label)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color.white)
                            .lineLimit(1)
                        Text(ByteFormat.string(tile.sizeBytes, approximate: tile.node?.isApproximate ?? false))
                            .font(.system(size: 11, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(tileColor)
                        Text(String(format: "(%.1f%%)", share))
                            .font(.system(size: 10))
                            .monospacedDigit()
                            .foregroundStyle(Color.white.opacity(0.50))
                        Spacer()
                        Text(tile.node?.isDirectory == true ? "Click to open folder" : (tile.node != nil ? "Click for Quick Look" : "Switch to List view"))
                            .font(.system(size: 10))
                            .foregroundStyle(Color.white.opacity(0.48))
                    } else {
                        Image(systemName: "cursorarrow.motionlines")
                            .font(.system(size: 10))
                            .foregroundStyle(theme.accent.opacity(0.75))
                        Text("Hover any tile to inspect · Click folder to drill down · Right-click to Reveal or Trash")
                            .font(.system(size: 10.5))
                            .foregroundStyle(Color.white.opacity(0.48))
                            .lineLimit(1)
                        Spacer()
                    }
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 6.5)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.white.opacity(0.045))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.65))
                )
            }
        }
        .padding(18)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), tint: theme.accent, fillOpacity: 0.20, elevated: true)
    }

    // MARK: - Large Files Panel (> 50 MB)

    private var largeFilesPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Large Files (>50 MB)")
                    .font(.system(size: 14.5, design: .serif))
                    .foregroundStyle(Color.white)
                Spacer()
                Text("\(vm.spaceLens.largeFiles.count)")
                    .font(.system(size: 11, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(LusterSemantic.amber)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(LusterSemantic.amber.opacity(0.14)))
            }

            if vm.spaceLens.largeFiles.isEmpty && !vm.spaceLens.isScanning {
                emptyPlaceholder("No individual files over 50 MB in this folder.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 7) {
                        ForEach(vm.spaceLens.largeFiles) { file in
                            let iconSpec = FileTypeIcon.symbol(for: file.path, isDirectory: false)

                            HStack(spacing: 8) {
                                Image(systemName: iconSpec.icon)
                                    .font(.system(size: 12))
                                    .foregroundStyle(iconSpec.tint ?? LusterSemantic.amber)
                                    .frame(width: 24, height: 24)
                                    .background(
                                        RoundedRectangle(cornerRadius: 7)
                                            .fill((iconSpec.tint ?? LusterSemantic.amber).opacity(0.12))
                                    )

                                VStack(alignment: .leading, spacing: 1.5) {
                                    Text(file.name)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(Color.white.opacity(0.92))
                                        .lineLimit(1)
                                    if let rel = file.relativeParent {
                                        Text(rel)
                                            .font(.system(size: 9.5, design: .monospaced))
                                            .foregroundStyle(Color.white.opacity(0.38))
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                    }
                                    Text(ByteFormat.string(file.sizeBytes))
                                        .font(.system(size: 11, weight: .semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(LusterSemantic.amber)
                                }
                                .help(ByteFormat.abbreviateHome(file.path))

                                Spacer(minLength: 4)

                                Button {
                                    QuickLookCoordinator.shared.preview(path: file.path)
                                } label: {
                                    Image(systemName: "eye")
                                        .font(.system(size: 10))
                                        .foregroundStyle(Color.white.opacity(0.65))
                                        .frame(width: 23, height: 23)
                                        .background(Circle().fill(Color.white.opacity(0.07)))
                                }
                                .buttonStyle(.plain)
                                .help("Quick Look Preview")

                                Button {
                                    vm.revealInFinder(file.path)
                                } label: {
                                    Image(systemName: "folder")
                                        .font(.system(size: 10))
                                        .foregroundStyle(Color.white.opacity(0.65))
                                        .frame(width: 23, height: 23)
                                        .background(Circle().fill(Color.white.opacity(0.07)))
                                }
                                .buttonStyle(.plain)
                                .help("Reveal in Finder")

                                Button {
                                    nodeToTrash = file
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 10))
                                        .foregroundStyle(LusterSemantic.coral)
                                        .frame(width: 23, height: 23)
                                        .background(Circle().fill(LusterSemantic.coral.opacity(0.14)))
                                }
                                .buttonStyle(.plain)
                                .help("Move to Trash…")
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .glassRowSurface(cornerRadius: 12, accent: iconSpec.tint ?? LusterSemantic.amber)
                        }
                    }
                    .padding(.trailing, 4)
                }
            }
        }
        .padding(18)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), tint: theme.secondaryAccent, fillOpacity: 0.20, elevated: true)
    }

    // MARK: - Exact Duplicate File Finder Studio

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

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                HStack(spacing: 5) {
                    ForEach(quickFolders, id: \.0) { label, url in
                        let active = vm.spaceLens.duplicateRootURL.standardizedFileURL.path == url.standardizedFileURL.path
                        Button {
                            Task { await vm.spaceLens.scanDuplicates(at: url) }
                        } label: {
                            Text(label)
                                .font(.system(size: 11, weight: active ? .semibold : .regular))
                                .foregroundStyle(active ? Color.white : Color.white.opacity(0.60))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(active ? theme.accent.opacity(0.22) : Color.white.opacity(0.05)))
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer()

                HStack(spacing: 2) {
                    presetPill("Keep Oldest", active: vm.spaceLens.keepOldestDuplicates) {
                        vm.spaceLens.applyDuplicatePreset(keepOldest: true)
                    }
                    presetPill("Keep Newest", active: !vm.spaceLens.keepOldestDuplicates) {
                        vm.spaceLens.applyDuplicatePreset(keepOldest: false)
                    }
                }
                .padding(2.5)
                .liquidGlass(in: Capsule(), tint: LusterSemantic.amber, fillOpacity: 0.14)

                Button {
                    confirmTrashDuplicates = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "trash")
                            .font(.system(size: 11, weight: .semibold))
                        Text(selectedCount > 0 ? "Trash \(ByteFormat.string(selectedBytes))" : "Nothing Selected")
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .foregroundStyle(selectedCount > 0 ? Color(red: 0.04, green: 0.06, blue: 0.10) : Color.white.opacity(0.42))
                    .padding(.horizontal, 13)
                    .padding(.vertical, 6.5)
                    .background(
                        Capsule().fill(
                            selectedCount > 0
                                ? LinearGradient(colors: [Color.white, theme.accent], startPoint: .topLeading, endPoint: .bottomTrailing)
                                : LinearGradient(colors: [Color.white.opacity(0.08), Color.white.opacity(0.06)], startPoint: .topLeading, endPoint: .bottomTrailing)
                        )
                    )
                }
                .buttonStyle(LusterTactileButtonStyle())
                .disabled(selectedCount == 0 || vm.spaceLens.isScanningDuplicates)
            }

            if vm.spaceLens.isScanningDuplicates {
                scanningPlaceholder("Verifying exact SHA-256 duplicates (>1 MB)…")
            } else if vm.spaceLens.duplicateGroups.isEmpty {
                emptyPlaceholder("No exact duplicate files over 1 MB found in \(vm.spaceLens.duplicateRootURL.lastPathComponent).")
            } else {
                HStack {
                    Text("\(ByteFormat.count(vm.spaceLens.duplicateGroups.count, singular: "duplicate set")) · \(ByteFormat.string(vm.spaceLens.duplicatesTotalReclaimableBytes)) reclaimable")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(theme.accent)
                    Spacer()
                    Text("Verified with streaming SHA-256 · Hardlinks automatically ignored")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.white.opacity(0.42))
                }

                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(vm.spaceLens.duplicateGroups) { group in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Image(systemName: "doc.on.doc.fill")
                                        .font(.system(size: 12))
                                        .foregroundStyle(LusterSemantic.amber)
                                    Text(group.sampleName)
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundStyle(Color.white.opacity(0.94))
                                        .lineLimit(1)
                                    Text("\(group.files.count) identical copies · \(ByteFormat.string(group.fileSizeBytes)) each")
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(Color.white.opacity(0.50))
                                    Spacer()
                                    Text("Save \(ByteFormat.string(group.reclaimableBytes))")
                                        .font(.system(size: 11, weight: .semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(LusterSemantic.emerald)
                                }

                                Divider().overlay(Color.white.opacity(0.07))

                                ForEach(group.files) { file in
                                    HStack(spacing: 9) {
                                        Button {
                                            vm.spaceLens.toggleDuplicateFile(groupID: group.id, fileID: file.id)
                                        } label: {
                                            Image(systemName: file.isSelected ? "checkmark.square.fill" : "square")
                                                .font(.system(size: 13))
                                                .foregroundStyle(file.isSelected ? theme.accent : Color.white.opacity(0.32))
                                        }
                                        .buttonStyle(.plain)

                                        VStack(alignment: .leading, spacing: 1) {
                                            HStack(spacing: 6) {
                                                Text(file.name)
                                                    .font(.system(size: 11.5, weight: .medium))
                                                    .foregroundStyle(Color.white.opacity(0.90))
                                                    .lineLimit(1)
                                                if !file.isSelected {
                                                    Text("KEEP")
                                                        .font(.system(size: 8, weight: .bold))
                                                        .tracking(0.8)
                                                        .foregroundStyle(LusterSemantic.emerald)
                                                        .padding(.horizontal, 5)
                                                        .padding(.vertical, 1)
                                                        .background(Capsule().fill(LusterSemantic.emerald.opacity(0.16)))
                                                }
                                            }
                                            Text(file.relativeParent)
                                                .font(.system(size: 9.5, design: .monospaced))
                                                .foregroundStyle(Color.white.opacity(0.40))
                                                .lineLimit(1)
                                                .truncationMode(.middle)
                                        }

                                        Spacer()

                                        if let date = file.modifiedAt {
                                            Text(date.formatted(date: .abbreviated, time: .omitted))
                                                .font(.system(size: 10))
                                                .foregroundStyle(Color.white.opacity(0.45))
                                        }

                                        Button {
                                            QuickLookCoordinator.shared.preview(path: file.path)
                                        } label: {
                                            Image(systemName: "eye")
                                                .font(.system(size: 10))
                                                .foregroundStyle(Color.white.opacity(0.60))
                                                .frame(width: 22, height: 22)
                                                .background(Circle().fill(Color.white.opacity(0.06)))
                                        }
                                        .buttonStyle(.plain)
                                        .help("Quick Look Preview")

                                        Button {
                                            vm.revealInFinder(file.path)
                                        } label: {
                                            Image(systemName: "folder")
                                                .font(.system(size: 10))
                                                .foregroundStyle(Color.white.opacity(0.60))
                                                .frame(width: 22, height: 22)
                                                .background(Circle().fill(Color.white.opacity(0.06)))
                                        }
                                        .buttonStyle(.plain)
                                        .help("Reveal in Finder")
                                    }
                                    .padding(.vertical, 3)
                                }
                            }
                            .padding(13)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(Color.white.opacity(0.04))
                                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.75))
                            )
                        }
                    }
                    .padding(.trailing, 4)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), tint: theme.accent, fillOpacity: 0.20, elevated: true)
    }

    private func presetPill(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10.5, weight: active ? .semibold : .regular))
                .foregroundStyle(active ? Color.white : Color.white.opacity(0.55))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(active ? LusterSemantic.amber.opacity(0.24) : Color.clear))
        }
        .buttonStyle(.plain)
    }

    private func scanningPlaceholder(_ text: String) -> some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                VStack(spacing: 10) {
                    ProgressView().controlSize(.regular)
                    Text(text)
                        .font(.system(size: 12.5, design: .serif))
                        .italic()
                        .foregroundStyle(Color.white.opacity(0.6))
                }
                Spacer()
            }
            Spacer()
        }
    }

    private func emptyPlaceholder(_ text: String) -> some View {
        VStack {
            Spacer()
            Text(text)
                .font(.system(size: 12.5, design: .serif))
                .italic()
                .foregroundStyle(Color.white.opacity(0.48))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
            Spacer()
        }
    }
}
