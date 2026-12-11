import SwiftUI

/// Interactive Storage Map & Large Files Lens with folder drill-down and safe Trash actions.
struct SpaceLensView: View {
    @Bindable var vm: LusterViewModel

    private let palette: [Color] = [
        Color(red: 63.0 / 255.0, green: 242.0 / 255.0, blue: 1.0),
        Color(red: 1.0, green: 180.0 / 255.0, blue: 94.0 / 255.0),
        Color(red: 0.65, green: 0.56, blue: 1.0),
        Color(red: 0.34, green: 0.88, blue: 0.68),
        Color(red: 1.0, green: 0.48, blue: 0.68),
        Color(red: 0.48, green: 0.74, blue: 1.0)
    ]

    var body: some View {
        VStack(spacing: 14) {
            // Top Breadcrumb & Folder Picker Strip
            HStack(spacing: 10) {
                if !vm.spaceLensStack.isEmpty {
                    Button {
                        Task { await vm.navigateSpaceLensBack() }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 11, weight: .semibold))
                            Text("Back")
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .foregroundStyle(Color.white.opacity(0.90))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .liquidGlass(in: Capsule(), tint: vm.themeID.accent, fillOpacity: 0.16)
                    }
                    .buttonStyle(.plain)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text("Space Lens · \(vm.spaceLensURL.lastPathComponent)")
                        .font(.system(size: 16, design: .serif))
                        .foregroundStyle(Color.white)
                    Text(vm.spaceLensURL.path.replacingOccurrences(of: FileManager.default.homeDirectoryForCurrentUser.path, with: "~"))
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(Color.white.opacity(0.46))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                Spacer()

                if vm.spaceLensTotalBytes > 0 {
                    Text("Scanned \(ByteFormat.string(vm.spaceLensTotalBytes))")
                        .font(.system(size: 11.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(vm.themeID.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(vm.themeID.accent.opacity(0.14)))
                }

                Button {
                    vm.chooseSpaceLensFolder()
                } label: {
                    Label("Choose Folder", systemImage: "folder.badge.plus")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.88))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .liquidGlass(in: Capsule(), tint: .white, fillOpacity: 0.14)
                }
                .buttonStyle(.plain)

                Button {
                    Task { await vm.scanSpaceLens(at: vm.spaceLensURL, pushStack: false) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.85))
                        .frame(width: 28, height: 28)
                        .liquidGlass(in: Circle(), tint: vm.themeID.accent, fillOpacity: 0.16)
                }
                .buttonStyle(.plain)
                .disabled(vm.isScanningSpaceLens)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .liquidGlass(in: RoundedRectangle(cornerRadius: 18, style: .continuous), tint: vm.themeID.accent, fillOpacity: 0.22)

            // Main Split: Left Proportional Folder Lens + Right Largest Files (> 50 MB)
            HStack(spacing: 14) {
                folderBreakdownPanel
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                largeFilesPanel
                    .frame(width: 330)
                    .frame(maxHeight: .infinity)
            }
        }
        .onAppear {
            if !vm.hasScannedSpaceLens && !vm.isScanningSpaceLens {
                Task { await vm.scanSpaceLens(at: vm.spaceLensURL, pushStack: false) }
            }
        }
    }

    private var folderBreakdownPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Proportional Storage Map")
                    .font(.system(size: 14.5, design: .serif))
                    .foregroundStyle(Color.white)
                Spacer()
                Text("Click a folder to drill down")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color.white.opacity(0.45))
            }

            // Proportional Segmented Storage Ribbon
            if !vm.spaceNodes.isEmpty && vm.spaceLensTotalBytes > 0 {
                GeometryReader { geo in
                    HStack(spacing: 2.5) {
                        ForEach(Array(vm.spaceNodes.prefix(8).enumerated()), id: \.element.id) { idx, node in
                            let ratio = max(0.03, Double(node.sizeBytes) / Double(vm.spaceLensTotalBytes))
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(palette[idx % palette.count].opacity(0.82))
                                .frame(width: max(8, geo.size.width * CGFloat(ratio) - 2.5))
                                .help("\(node.name): \(ByteFormat.string(node.sizeBytes))")
                        }
                    }
                }
                .frame(height: 12)
                .padding(.bottom, 4)
            }

            if vm.isScanningSpaceLens {
                Spacer()
                HStack {
                    Spacer()
                    VStack(spacing: 10) {
                        ProgressView().controlSize(.regular)
                        Text("Mapping directory sizes…")
                            .font(.system(size: 12.5, design: .serif))
                            .italic()
                            .foregroundStyle(Color.white.opacity(0.6))
                    }
                    Spacer()
                }
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 7) {
                        ForEach(Array(vm.spaceNodes.prefix(24).enumerated()), id: \.element.id) { idx, node in
                            let share = vm.spaceLensTotalBytes > 0 ? Double(node.sizeBytes) / Double(vm.spaceLensTotalBytes) : 0
                            let col = palette[idx % palette.count]

                            HStack(spacing: 10) {
                                Image(systemName: node.isDirectory ? "folder.fill" : "doc.fill")
                                    .font(.system(size: 13))
                                    .foregroundStyle(col)
                                    .frame(width: 24)

                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(node.name)
                                            .font(.system(size: 12.5, weight: .medium))
                                            .foregroundStyle(Color.white.opacity(0.92))
                                            .lineLimit(1)
                                        Spacer()
                                        Text(ByteFormat.string(node.sizeBytes))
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

                                Button {
                                    vm.revealInFinder(node.path)
                                } label: {
                                    Image(systemName: "magnifyingglass")
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(Color.white.opacity(0.55))
                                        .frame(width: 24, height: 24)
                                        .background(Circle().fill(Color.white.opacity(0.06)))
                                }
                                .buttonStyle(.plain)
                                .help("Reveal in Finder")
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8.5)
                            .background(
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .fill(Color.white.opacity(0.04))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                                            .strokeBorder(Color.white.opacity(0.07), lineWidth: 0.7)
                                    )
                            )
                            .contentShape(Rectangle())
                            .onTapGesture {
                                if node.isDirectory {
                                    Task { await vm.scanSpaceLens(at: URL(fileURLWithPath: node.path, isDirectory: true), pushStack: true) }
                                }
                            }
                        }
                    }
                    .padding(.trailing, 4)
                }
            }
        }
        .padding(18)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), tint: vm.themeID.accent, fillOpacity: 0.20)
    }

    private var largeFilesPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Large Files (>50 MB)")
                    .font(.system(size: 14.5, design: .serif))
                    .foregroundStyle(Color.white)
                Spacer()
                Text("\(vm.largeFiles.count)")
                    .font(.system(size: 11, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(vm.themeID.secondaryAccent)
            }

            if vm.largeFiles.isEmpty && !vm.isScanningSpaceLens {
                Spacer()
                Text("No individual files over 50 MB in this folder.")
                    .font(.system(size: 12, design: .serif))
                    .italic()
                    .foregroundStyle(Color.white.opacity(0.45))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 7) {
                        ForEach(vm.largeFiles) { file in
                            HStack(spacing: 9) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(file.name)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(Color.white.opacity(0.92))
                                        .lineLimit(1)
                                    Text(ByteFormat.string(file.sizeBytes))
                                        .font(.system(size: 11, weight: .semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(vm.themeID.secondaryAccent)
                                }
                                Spacer()
                                Button {
                                    vm.revealInFinder(file.path)
                                } label: {
                                    Image(systemName: "folder")
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(Color.white.opacity(0.65))
                                        .frame(width: 24, height: 24)
                                        .background(Circle().fill(Color.white.opacity(0.07)))
                                }
                                .buttonStyle(.plain)
                                .help("Reveal in Finder")

                                Button {
                                    Task { await vm.trashSpaceNode(file) }
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(Color(red: 1.0, green: 0.48, blue: 0.52))
                                        .frame(width: 24, height: 24)
                                        .background(Circle().fill(Color(red: 1.0, green: 0.42, blue: 0.48).opacity(0.14)))
                                }
                                .buttonStyle(.plain)
                                .help("Move to Trash")
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Color.white.opacity(0.04))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .strokeBorder(Color.white.opacity(0.07), lineWidth: 0.7)
                                    )
                            )
                        }
                    }
                    .padding(.trailing, 4)
                }
            }
        }
        .padding(18)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), tint: vm.themeID.secondaryAccent, fillOpacity: 0.20)
    }
}
