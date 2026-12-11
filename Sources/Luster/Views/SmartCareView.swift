import SwiftUI

/// Shared Horological Scanner + Reviewable Category Cleanup Studio used by both Smart Care and Developer Junk.
struct JunkCleanupStudioView: View {
    @Bindable var vm: LusterViewModel
    let isDevMode: Bool

    @State private var confirmCleanAlert = false

    private var groups: [CleanCategoryGroup] {
        isDevMode ? vm.devJunkGroups : vm.smartCareGroups
    }

    private var isScanning: Bool {
        isDevMode ? vm.isScanningDevJunk : vm.isScanningSmartCare
    }

    private var isCleaning: Bool {
        isDevMode ? vm.isCleaningDevJunk : vm.isCleaningSmartCare
    }

    private var hasScanned: Bool {
        isDevMode ? vm.hasScannedDevJunk : vm.hasScannedSmartCare
    }

    private var totalBytes: Int64 {
        isDevMode ? vm.devJunkTotalBytes : vm.smartCareTotalBytes
    }

    private var selectedBytes: Int64 {
        isDevMode ? vm.devJunkSelectedBytes : vm.smartCareSelectedBytes
    }

    private var selectedCount: Int {
        isDevMode ? vm.devJunkSelectedItems.count : vm.smartCareSelectedItems.count
    }

    var body: some View {
        HStack(spacing: 16) {
            // LEFT PANEL: Swiss Horology Summary Dial & Actions
            summaryColumn
                .frame(width: 300)

            // RIGHT PANEL: Expandable Junk Categories with Exact File Previews
            categoriesColumn
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear {
            if isDevMode && !vm.hasScannedDevJunk && !vm.isScanningDevJunk {
                Task { await vm.runDevJunkScan() }
            }
        }
        .alert(
            vm.moveToTrashOnly ? "Move Selected Items to Trash?" : "Permanently Remove Selected Items?",
            isPresented: $confirmCleanAlert
        ) {
            Button("Cancel", role: .cancel) {}
            Button(vm.moveToTrashOnly ? "Move to Trash" : "Clean Now", role: .destructive) {
                Task {
                    if isDevMode {
                        await vm.cleanSelectedDevJunk()
                    } else {
                        await vm.cleanSelectedSmartCare()
                    }
                }
            }
        } message: {
            Text(
                vm.moveToTrashOnly
                    ? "\(selectedCount) items totaling \(ByteFormat.string(selectedBytes)) will be moved to Trash (items already in Trash will be emptied)."
                    : "\(selectedCount) items totaling \(ByteFormat.string(selectedBytes)) will be permanently deleted."
            )
        }
    }

    // MARK: - Left Horology Dial Column

    private var summaryColumn: some View {
        VStack(spacing: 16) {
            VStack(spacing: 3) {
                Text(isDevMode ? "DEVELOPER JUNK" : "SMART CARE")
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .tracking(2.6)
                    .foregroundStyle(vm.themeID.accent.opacity(0.88))
                Text(isDevMode ? "Build Caches & SDKs" : "System Hygiene")
                    .font(.system(size: 20, design: .serif))
                    .foregroundStyle(Color.white)
            }

            Spacer(minLength: 4)

            // Central Swiss Horology Ring
            ZStack {
                HorologyGaugeRing(
                    progress: isDevMode
                        ? (totalBytes > 0 ? Double(selectedBytes) / Double(max(1, totalBytes)) : 0.04)
                        : vm.storage.usedFraction,
                    accent: vm.themeID.accent,
                    secondaryAccent: vm.themeID.secondaryAccent,
                    diameter: 176,
                    isScanning: isScanning || isCleaning
                )

                VStack(spacing: 3) {
                    if isScanning {
                        Text("Scanning…")
                            .font(.system(size: 18, weight: .light, design: .serif))
                            .foregroundStyle(Color.white)
                        Text("Inspecting macOS")
                            .font(.system(size: 10.5))
                            .foregroundStyle(Color.white.opacity(0.5))
                    } else if isCleaning {
                        Text("Polishing…")
                            .font(.system(size: 18, weight: .light, design: .serif))
                            .foregroundStyle(vm.themeID.accent)
                        Text("Safely reclaiming")
                            .font(.system(size: 10.5))
                            .foregroundStyle(Color.white.opacity(0.5))
                    } else {
                        Text(ByteFormat.string(selectedBytes))
                            .font(.system(size: 27, weight: .ultraLight))
                            .monospacedDigit()
                            .foregroundStyle(Color.white)
                            .contentTransition(.numericText())
                        Text(selectedCount > 0 ? "selected to clean" : "all spotless")
                            .font(.system(size: 11, design: .serif))
                            .italic()
                            .foregroundStyle(Color.white.opacity(0.56))
                    }
                }
            }
            .frame(height: 202)

            // Mini Storage & Lifetime Metrics
            VStack(spacing: 8) {
                HStack {
                    metricPill(label: "Free Disk", value: ByteFormat.compactGB(vm.storage.availableBytes), tint: vm.themeID.accent)
                    metricPill(label: "Found", value: ByteFormat.string(totalBytes), tint: vm.themeID.secondaryAccent)
                }
                HStack {
                    metricPill(label: "Purgeable", value: ByteFormat.compactGB(vm.storage.purgeableBytes), tint: Color.white.opacity(0.7))
                    metricPill(label: "Lifetime Saved", value: ByteFormat.string(vm.totalReclaimedAllTime), tint: Color(red: 0.35, green: 0.90, blue: 0.65))
                }
            }

            Spacer(minLength: 4)

            // Safety Mode Indicator
            HStack(spacing: 6) {
                Image(systemName: vm.moveToTrashOnly ? "shield.checkered" : "bolt.shield")
                    .font(.system(size: 11))
                    .foregroundStyle(vm.moveToTrashOnly ? Color(red: 0.35, green: 0.90, blue: 0.65) : vm.themeID.secondaryAccent)
                Text(vm.moveToTrashOnly ? "Safe Mode · Moves to Trash first" : "Direct Evict · Permanent delete")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color.white.opacity(0.62))
            }

            // Primary Action Buttons
            VStack(spacing: 8) {
                Button {
                    confirmCleanAlert = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 12.5, weight: .semibold))
                        Text(selectedCount > 0 ? "Clean \(ByteFormat.string(selectedBytes))" : "Nothing Selected")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundStyle(selectedCount > 0 ? Color(red: 0.04, green: 0.06, blue: 0.10) : Color.white.opacity(0.45))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(
                        Capsule()
                            .fill(
                                selectedCount > 0
                                    ? LinearGradient(colors: [Color.white, vm.themeID.accent], startPoint: .topLeading, endPoint: .bottomTrailing)
                                    : LinearGradient(colors: [Color.white.opacity(0.10), Color.white.opacity(0.06)], startPoint: .topLeading, endPoint: .bottomTrailing)
                            )
                    )
                    .shadow(color: selectedCount > 0 ? vm.themeID.accent.opacity(0.45) : .clear, radius: 12, y: 3)
                }
                .buttonStyle(.plain)
                .disabled(selectedCount == 0 || isScanning || isCleaning)

                Button {
                    Task {
                        if isDevMode {
                            await vm.runDevJunkScan()
                        } else {
                            await vm.runSmartCareScan()
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11, weight: .medium))
                        Text(isScanning ? "Scanning…" : "Rescan Mac")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundStyle(Color.white.opacity(0.84))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .liquidGlass(in: Capsule(), tint: .white, fillOpacity: 0.14)
                }
                .buttonStyle(.plain)
                .disabled(isScanning || isCleaning)
            }
        }
        .padding(20)
        .frame(maxHeight: .infinity)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous), tint: vm.themeID.accent, fillOpacity: 0.24)
    }

    private func metricPill(label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased())
                .font(.system(size: 8.5, weight: .semibold))
                .tracking(1.0)
                .foregroundStyle(Color.white.opacity(0.44))
            Text(value)
                .font(.system(size: 12.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(tint)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.white.opacity(0.045))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.7)
                )
        )
    }

    // MARK: - Right Expandable Category List

    private var categoriesColumn: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(isDevMode ? "Toolchain & Build Caches" : "Reclaimable Categories")
                        .font(.system(size: 16, design: .serif))
                        .foregroundStyle(Color.white)
                    Text("Click any category to inspect exact folders and reveal in Finder before cleaning")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(0.48))
                }
                Spacer()
                if hasScanned {
                    Text("\(groups.reduce(0) { $0 + $1.items.count }) items found")
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(vm.themeID.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(vm.themeID.accent.opacity(0.14)))
                }
            }
            .padding(.horizontal, 4)

            ScrollView {
                LazyVStack(spacing: 9) {
                    ForEach(groups) { group in
                        categoryCard(group)
                    }
                    if !hasScanned && !isScanning {
                        Text("Click Rescan Mac to inspect reclaimable space.")
                            .font(.system(size: 13, design: .serif))
                            .italic()
                            .foregroundStyle(Color.white.opacity(0.5))
                            .padding(.top, 40)
                    }
                }
                .padding(.trailing, 4)
            }
        }
        .padding(18)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous), tint: vm.themeID.secondaryAccent, fillOpacity: 0.20)
    }

    private func categoryCard(_ group: CleanCategoryGroup) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 11) {
                // Category Checkbox
                Button {
                    vm.toggleCategorySelection(group.kind, inDev: isDevMode)
                } label: {
                    Image(systemName: group.allSelected ? "checkmark.circle.fill" : (group.selectedCount > 0 ? "minus.circle.fill" : "circle"))
                        .font(.system(size: 16))
                        .foregroundStyle(group.selectedCount > 0 ? vm.themeID.accent : Color.white.opacity(0.30))
                }
                .buttonStyle(.plain)
                .disabled(group.items.isEmpty)

                // Category Icon
                Image(systemName: group.kind.icon)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(group.totalBytes > 0 ? vm.themeID.accent : Color.white.opacity(0.32))
                    .frame(width: 30, height: 30)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(vm.themeID.accent.opacity(group.totalBytes > 0 ? 0.14 : 0.05))
                    )

                // Title & Subtitle
                VStack(alignment: .leading, spacing: 1.5) {
                    HStack(spacing: 6) {
                        Text(group.kind.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(group.items.isEmpty ? 0.45 : 0.94))
                        if !group.kind.defaultSelected && !group.items.isEmpty {
                            Text("OPT-IN")
                                .font(.system(size: 8.5, weight: .bold))
                                .tracking(0.8)
                                .foregroundStyle(vm.themeID.secondaryAccent)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(vm.themeID.secondaryAccent.opacity(0.16)))
                        }
                    }
                    Text(group.items.isEmpty ? "Clean · 0 items" : "\(group.items.count) items · \(group.kind.subtitle)")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Color.white.opacity(0.45))
                        .lineLimit(1)
                }

                Spacer()

                Text(group.totalBytes > 0 ? ByteFormat.string(group.totalBytes) : "0 KB")
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(group.selectedBytes > 0 ? Color.white : Color.white.opacity(0.42))

                if !group.items.isEmpty {
                    Image(systemName: group.isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.46))
                        .frame(width: 20)
                }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
            .onTapGesture {
                guard !group.items.isEmpty else { return }
                vm.toggleCategoryExpanded(group.kind, inDev: isDevMode)
            }

            if group.isExpanded && !group.items.isEmpty {
                Divider().overlay(Color.white.opacity(0.07))
                VStack(spacing: 0) {
                    ForEach(group.items.prefix(40)) { item in
                        HStack(spacing: 9) {
                            Button {
                                vm.toggleItemSelection(itemID: item.id, category: group.kind, inDev: isDevMode)
                            } label: {
                                Image(systemName: item.isSelected ? "checkmark.square.fill" : "square")
                                    .font(.system(size: 13))
                                    .foregroundStyle(item.isSelected ? vm.themeID.accent : Color.white.opacity(0.28))
                            }
                            .buttonStyle(.plain)

                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.name)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(Color.white.opacity(0.88))
                                    .lineLimit(1)
                                Text(item.path.replacingOccurrences(of: FileManager.default.homeDirectoryForCurrentUser.path, with: "~"))
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundStyle(Color.white.opacity(0.36))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }

                            Spacer()

                            Text(ByteFormat.string(item.sizeBytes))
                                .font(.system(size: 11, weight: .medium))
                                .monospacedDigit()
                                .foregroundStyle(Color.white.opacity(0.70))

                            Button {
                                vm.revealInFinder(item.path)
                            } label: {
                                Image(systemName: "folder")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(Color.white.opacity(0.50))
                                    .frame(width: 22, height: 22)
                                    .background(Circle().fill(Color.white.opacity(0.06)))
                            }
                            .buttonStyle(.plain)
                            .help("Reveal in Finder")
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(Color.white.opacity(group.isExpanded ? 0.065 : 0.04))
                .overlay(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .strokeBorder(
                            group.selectedBytes > 0 ? vm.themeID.accent.opacity(0.26) : Color.white.opacity(0.07),
                            lineWidth: 0.8
                        )
                )
        )
    }
}
