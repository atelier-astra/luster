import AppKit
import SwiftUI

/// Installed Applications Uninstaller (with ~/Library leftover detection) + Launch Agents inspector.
struct AppsManagerView: View {
    @Bindable var vm: LusterViewModel
    @State private var appToUninstall: InstalledAppItem?
    @State private var includeSupportOnUninstall = true

    var body: some View {
        VStack(spacing: 12) {
            // Sub-Tab Selector + Search Bar
            HStack(spacing: 12) {
                HStack(spacing: 4) {
                    subTabPill("Applications (\(vm.installedApps.count))", index: 0)
                    subTabPill("Launch Agents (\(vm.launchAgents.count))", index: 1)
                }
                .padding(3)
                .liquidGlass(in: Capsule(), tint: vm.themeID.accent, fillOpacity: 0.18)

                if vm.appsSubTab == 0 {
                    HStack(spacing: 7) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 11.5))
                            .foregroundStyle(Color.white.opacity(0.45))
                        TextField("Filter applications…", text: $vm.appSearchQuery)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12))
                            .foregroundStyle(Color.white)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6.5)
                    .frame(maxWidth: 260)
                    .liquidGlass(in: Capsule(), tint: .white, fillOpacity: 0.12)
                }

                Spacer()

                Button {
                    Task { await vm.runAppsScan() }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 10.5))
                        Text(vm.isScanningApps ? "Scanning…" : "Refresh")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(Color.white.opacity(0.85))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .liquidGlass(in: Capsule(), tint: vm.themeID.accent, fillOpacity: 0.16)
                }
                .buttonStyle(.plain)
                .disabled(vm.isScanningApps)
            }

            if vm.isScanningApps && !vm.hasScannedApps {
                Spacer()
                VStack(spacing: 10) {
                    ProgressView()
                    Text("Indexing installed applications & Library support files…")
                        .font(.system(size: 13, design: .serif))
                        .italic()
                        .foregroundStyle(Color.white.opacity(0.6))
                }
                Spacer()
            } else if vm.appsSubTab == 0 {
                HStack(spacing: 14) {
                    appListPanel
                        .frame(width: 340)
                    appDetailPanel
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                launchAgentsPanel
            }
        }
        .onAppear {
            if !vm.hasScannedApps && !vm.isScanningApps {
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
                Text(
                    includeSupportOnUninstall
                        ? "\(app.name) plus \(app.supportArtifacts.count) associated Library files (\(ByteFormat.string(app.totalBytes))) will be safely moved to Trash."
                        : "\(app.name) (\(ByteFormat.string(app.bundleSizeBytes))) will be moved to Trash."
                )
            }
        }
    }

    private func subTabPill(_ title: String, index: Int) -> some View {
        let active = vm.appsSubTab == index
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                vm.appsSubTab = index
            }
        } label: {
            Text(title)
                .font(.system(size: 11.5, weight: active ? .semibold : .regular))
                .foregroundStyle(active ? Color.white : Color.white.opacity(0.55))
                .padding(.horizontal, 12)
                .padding(.vertical, 5.5)
                .background(
                    Capsule().fill(active ? vm.themeID.accent.opacity(0.24) : Color.clear)
                )
        }
        .buttonStyle(.plain)
    }

    private var appListPanel: some View {
        ScrollView {
            LazyVStack(spacing: 6) {
                ForEach(vm.filteredApps) { app in
                    let selected = vm.selectedApp?.id == app.id
                    HStack(spacing: 10) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: app.path))
                            .resizable()
                            .frame(width: 28, height: 28)

                        VStack(alignment: .leading, spacing: 1) {
                            Text(app.name)
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.94))
                                .lineLimit(1)
                            Text("v\(app.version) · \(app.supportArtifacts.count) support files")
                                .font(.system(size: 10))
                                .foregroundStyle(Color.white.opacity(0.45))
                                .lineLimit(1)
                        }

                        Spacer()

                        Text(ByteFormat.string(app.totalBytes))
                            .font(.system(size: 11.5, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(selected ? vm.themeID.accent : Color.white.opacity(0.75))
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(selected ? vm.themeID.accent.opacity(0.16) : Color.white.opacity(0.035))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(selected ? vm.themeID.accent.opacity(0.55) : Color.white.opacity(0.06), lineWidth: 0.8)
                            )
                    )
                    .contentShape(Rectangle())
                    .onTapGesture {
                        vm.selectedAppID = app.id
                    }
                }
            }
            .padding(.trailing, 4)
        }
        .padding(14)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), tint: vm.themeID.accent, fillOpacity: 0.20)
    }

    private var appDetailPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let app = vm.selectedApp {
                HStack(spacing: 14) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: app.path))
                        .resizable()
                        .frame(width: 52, height: 52)
                        .shadow(color: Color.black.opacity(0.35), radius: 8, y: 3)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(app.name)
                            .font(.system(size: 20, design: .serif))
                            .foregroundStyle(Color.white)
                        Text(app.bundleID.isEmpty ? app.path : "\(app.bundleID) · v\(app.version)")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(Color.white.opacity(0.50))
                            .lineLimit(1)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(ByteFormat.string(app.totalBytes))
                            .font(.system(size: 21, weight: .ultraLight))
                            .monospacedDigit()
                            .foregroundStyle(vm.themeID.accent)
                        Text("Bundle \(ByteFormat.string(app.bundleSizeBytes))")
                            .font(.system(size: 10))
                            .foregroundStyle(Color.white.opacity(0.45))
                    }
                }

                Divider().overlay(Color.white.opacity(0.08))

                HStack {
                    Text("Associated Library Files (\(app.supportArtifacts.count))")
                        .font(.system(size: 13.5, design: .serif))
                        .foregroundStyle(Color.white)
                    Spacer()
                    Toggle("Include in Uninstall", isOn: $includeSupportOnUninstall)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(0.70))
                        .tint(vm.themeID.accent)
                }

                if app.supportArtifacts.isEmpty {
                    Text("No extra caches, preferences, or Application Support folders detected for this app.")
                        .font(.system(size: 12, design: .serif))
                        .italic()
                        .foregroundStyle(Color.white.opacity(0.46))
                        .padding(.vertical, 20)
                } else {
                    ScrollView {
                        VStack(spacing: 6) {
                            ForEach(app.supportArtifacts) { art in
                                HStack(spacing: 10) {
                                    Image(systemName: "doc.badge.gearshape")
                                        .font(.system(size: 12))
                                        .foregroundStyle(vm.themeID.secondaryAccent)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(art.label)
                                            .font(.system(size: 11.5, weight: .medium))
                                            .foregroundStyle(Color.white.opacity(0.90))
                                        Text(art.path.replacingOccurrences(of: FileManager.default.homeDirectoryForCurrentUser.path, with: "~"))
                                            .font(.system(size: 9.5, design: .monospaced))
                                            .foregroundStyle(Color.white.opacity(0.40))
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                    }
                                    Spacer()
                                    Text(ByteFormat.string(art.sizeBytes))
                                        .font(.system(size: 11, weight: .semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(Color.white.opacity(0.75))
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

                Spacer()

                HStack(spacing: 10) {
                    Button {
                        vm.revealInFinder(app.path)
                    } label: {
                        Label("Reveal in Finder", systemImage: "folder")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.86))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8.5)
                            .liquidGlass(in: Capsule(), tint: .white, fillOpacity: 0.14)
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    if app.isAppleSystemApp {
                        Text("Protected Apple App")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.45))
                    } else {
                        Button {
                            appToUninstall = app
                        } label: {
                            Label("Clean Uninstall to Trash", systemImage: "trash")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color.white)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8.5)
                                .background(
                                    Capsule()
                                        .fill(Color(red: 0.92, green: 0.30, blue: 0.38).opacity(0.85))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else {
                Spacer()
                Text("Select an application to inspect its bundle and Library leftovers.")
                    .font(.system(size: 13, design: .serif))
                    .italic()
                    .foregroundStyle(Color.white.opacity(0.5))
                    .frame(maxWidth: .infinity)
                Spacer()
            }
        }
        .padding(20)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), tint: vm.themeID.secondaryAccent, fillOpacity: 0.20)
    }

    private var launchAgentsPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("User Launch Agents")
                        .font(.system(size: 16, design: .serif))
                        .foregroundStyle(Color.white)
                    Text("Background startup items in ~/Library/LaunchAgents")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(0.48))
                }
                Spacer()
            }

            if vm.launchAgents.isEmpty {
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
                        ForEach(vm.launchAgents) { agent in
                            HStack(spacing: 12) {
                                Image(systemName: agent.runAtLoad ? "bolt.circle.fill" : "clock.circle")
                                    .font(.system(size: 16))
                                    .foregroundStyle(agent.runAtLoad ? vm.themeID.secondaryAccent : Color.white.opacity(0.45))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(agent.label)
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundStyle(Color.white.opacity(0.92))
                                    Text(agent.program)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(Color.white.opacity(0.45))
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }

                                Spacer()

                                if agent.runAtLoad {
                                    Text("RUNS AT LOGIN")
                                        .font(.system(size: 8.5, weight: .bold))
                                        .tracking(0.8)
                                        .foregroundStyle(vm.themeID.secondaryAccent)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(vm.themeID.secondaryAccent.opacity(0.16)))
                                }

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

                                Button {
                                    Task { await vm.trashLaunchAgent(agent) }
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 11))
                                        .foregroundStyle(Color(red: 1.0, green: 0.48, blue: 0.52))
                                        .frame(width: 26, height: 26)
                                        .background(Circle().fill(Color(red: 1.0, green: 0.42, blue: 0.48).opacity(0.14)))
                                }
                                .buttonStyle(.plain)
                                .help("Move Launch Agent plist to Trash")
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .fill(Color.white.opacity(0.04))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                                            .strokeBorder(Color.white.opacity(0.07), lineWidth: 0.7)
                                    )
                            )
                        }
                    }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), tint: vm.themeID.accent, fillOpacity: 0.20)
    }
}
