import AppKit
import SwiftUI

struct MainView: View {
    @Bindable var vm: LusterViewModel

    var body: some View {
        ZStack {
            // 1. Living Atelier Astra Liquid Glass Backdrop
            backdropLayer

            // 2. Main Vertical Studio Layout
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

            // 3. Subtle Bottom Toast Status Banner
            if let banner = vm.statusBanner {
                VStack {
                    Spacer()
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(vm.themeID.accent)
                        Text(banner)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color.white)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .liquidGlass(in: Capsule(), tint: vm.themeID.accent, fillOpacity: 0.42)
                    .shadow(color: Color.black.opacity(0.45), radius: 14, y: 6)
                    .padding(.bottom, 22)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(30)
            }
        }
        .background(LusterWindowConfigurator())
        .preferredColorScheme(.dark)
        .animation(.easeInOut(duration: 0.35), value: vm.themeID)
        .animation(.easeInOut(duration: 0.22), value: vm.selectedTab)
        .animation(.easeInOut(duration: 0.22), value: vm.isShowingSettings)
        .alert("Empty Trash Permanently?", isPresented: $vm.showEmptyTrashConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Empty Trash", role: .destructive) {
                Task { await vm.emptyTrash() }
            }
        } message: {
            Text("\(vm.trashItemCount) items totaling \(ByteFormat.string(vm.trashBytes)) in ~/.Trash will be permanently deleted to free disk space.")
        }
    }

    // MARK: - Backdrop

    private var backdropLayer: some View {
        ZStack {
            if vm.isTranslucentGlass {
                DesktopBlurBackdrop()
                    .ignoresSafeArea()
            }

            LinearGradient(
                colors: [
                    vm.themeID.baseTop.opacity(vm.isTranslucentGlass ? 0.66 : 1.0),
                    vm.themeID.baseMid.opacity(vm.isTranslucentGlass ? 0.58 : 1.0),
                    vm.themeID.baseBottom.opacity(vm.isTranslucentGlass ? 0.72 : 1.0)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            RadialGradient(
                colors: [vm.themeID.accent.opacity(0.14), Color.clear],
                center: UnitPoint(x: 0.16, y: 0.12),
                startRadius: 20,
                endRadius: 520
            )
            .ignoresSafeArea()

            RadialGradient(
                colors: [vm.themeID.secondaryAccent.opacity(0.11), Color.clear],
                center: UnitPoint(x: 0.88, y: 0.88),
                startRadius: 20,
                endRadius: 480
            )
            .ignoresSafeArea()
        }
    }

    // MARK: - Top Navigation Bar

    private var topNavigationBar: some View {
        HStack(spacing: 12) {
            // Atelier Astra Brand (cleared of macOS traffic lights)
            HStack(spacing: 9) {
                AtelierAstraMark(size: 24)
                VStack(alignment: .leading, spacing: 0.5) {
                    Text("Luster")
                        .font(.system(size: 16, design: .serif))
                        .foregroundStyle(Color.white.opacity(0.96))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    Text("BY ATELIER ASTRA")
                        .font(.system(size: 7.5, weight: .semibold, design: .rounded))
                        .tracking(1.1)
                        .foregroundStyle(vm.themeID.accent.opacity(0.76))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.leading, 56)

            Spacer()

            // Sculptural Liquid Glass 5-Tab Capsule
            HStack(spacing: 3) {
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
                        .foregroundStyle(selected ? Color.white : Color.white.opacity(0.50))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background {
                            if selected {
                                Capsule()
                                    .fill(
                                        LinearGradient(
                                            colors: [vm.themeID.accent.opacity(0.24), vm.themeID.accent.opacity(0.08)],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                    )
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .liquidGlass(in: Capsule(), tint: vm.themeID.accent, fillOpacity: 0.24)

            Spacer()

            // Right Minimal Glass Orbs: Empty Trash (live when non-empty) + Sound + Translucent Glass + Settings
            HStack(spacing: 7) {
                Button {
                    vm.showEmptyTrashConfirmation = true
                } label: {
                    HStack(spacing: 4.5) {
                        Image(systemName: vm.trashItemCount > 0 ? "trash.fill" : "trash")
                            .font(.system(size: 11, weight: .medium))
                        if vm.trashItemCount > 0 {
                            Text(ByteFormat.string(vm.trashBytes))
                                .font(.system(size: 10.5, weight: .semibold))
                                .monospacedDigit()
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .foregroundStyle(vm.trashItemCount > 0 ? vm.themeID.secondaryAccent : Color.white.opacity(0.45))
                    .padding(.horizontal, vm.trashItemCount > 0 ? 10 : 8.5)
                    .frame(height: 30)
                    .liquidGlass(
                        in: Capsule(),
                        tint: vm.trashItemCount > 0 ? vm.themeID.secondaryAccent : .white,
                        fillOpacity: vm.trashItemCount > 0 ? 0.22 : 0.14
                    )
                }
                .buttonStyle(.plain)
                .disabled(vm.trashItemCount == 0 || vm.isEmptyingTrash)
                .help(vm.trashItemCount > 0 ? "Empty Trash (\(vm.trashItemCount) items · \(ByteFormat.string(vm.trashBytes))) (⌘⇧⌫)" : "Trash is empty")

                Button {
                    vm.soundEnabled.toggle()
                } label: {
                    Image(systemName: vm.soundEnabled ? "speaker.wave.2" : "speaker.slash")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(vm.soundEnabled ? vm.themeID.accent : Color.white.opacity(0.45))
                        .frame(width: 30, height: 30)
                        .liquidGlass(in: Circle(), tint: vm.soundEnabled ? vm.themeID.accent : .white, fillOpacity: 0.14)
                }
                .buttonStyle(.plain)
                .help("Toggle Completion Chimes (⌘M)")

                Button {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        vm.isTranslucentGlass.toggle()
                    }
                } label: {
                    Image(systemName: vm.isTranslucentGlass ? "square.on.square.intersection.dashed" : "square.on.square")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(vm.isTranslucentGlass ? vm.themeID.accent : Color.white.opacity(0.68))
                        .frame(width: 30, height: 30)
                        .liquidGlass(
                            in: Circle(),
                            tint: vm.isTranslucentGlass ? vm.themeID.accent : .white,
                            fillOpacity: vm.isTranslucentGlass ? 0.24 : 0.14
                        )
                }
                .buttonStyle(.plain)
                .help("Toggle Translucent Desktop Glass (⌘G)")

                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        vm.isShowingSettings.toggle()
                    }
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(vm.isShowingSettings ? vm.themeID.accent : Color.white.opacity(0.68))
                        .frame(width: 30, height: 30)
                        .liquidGlass(
                            in: Circle(),
                            tint: vm.isShowingSettings ? vm.themeID.accent : .white,
                            fillOpacity: vm.isShowingSettings ? 0.24 : 0.14
                        )
                }
                .buttonStyle(.plain)
                .help("Studio Preferences (⌘,)")
            }
        }
    }

    // MARK: - Studio Preferences & Cleanup History Panel

    private var settingsPanel: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Studio Preferences")
                            .font(.system(size: 20, design: .serif))
                            .foregroundStyle(Color.white)
                        Text("Safety defaults, visual themes, and translucent glass")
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
                            .liquidGlass(in: Capsule(), tint: vm.themeID.accent, fillOpacity: 0.22)
                    }
                    .buttonStyle(.plain)
                }

                Divider().overlay(Color.white.opacity(0.08))

                VStack(alignment: .leading, spacing: 8) {
                    Text("Studio Theme")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.80))
                    HStack(spacing: 8) {
                        ForEach(LusterThemeID.allCases) { t in
                            let selected = vm.themeID == t
                            Button {
                                vm.themeID = t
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
                            .buttonStyle(.plain)
                        }
                    }
                }

                Divider().overlay(Color.white.opacity(0.08))

                prefToggle(
                    title: "Safe Trash-First Cleaning",
                    subtitle: "Move cleaned caches & files to Trash instead of immediate permanent deletion",
                    isOn: $vm.moveToTrashOnly
                )
                prefToggle(
                    title: "Translucent Frosted Desktop Glass",
                    subtitle: "Subtle behind-window macOS vibrancy blur (⌘G)",
                    isOn: $vm.isTranslucentGlass
                )
                prefToggle(
                    title: "Harmonic Completion Chimes",
                    subtitle: "Play a quiet synthesized glass chord after scans & cleanups",
                    isOn: $vm.soundEnabled
                )

                Spacer()
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), tint: vm.themeID.accent, fillOpacity: 0.22)

            // Cleanup History Ledger
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Cleanup Ledger")
                        .font(.system(size: 16, design: .serif))
                        .foregroundStyle(Color.white)
                    Spacer()
                    Text(ByteFormat.string(vm.totalReclaimedAllTime) + " saved")
                        .font(.system(size: 11.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Color(red: 0.35, green: 0.90, blue: 0.65))
                }

                if vm.cleanupHistory.isEmpty {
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
                            ForEach(vm.cleanupHistory) { rec in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(rec.summary)
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundStyle(Color.white.opacity(0.90))
                                        Text("\(rec.itemsCleaned) items · \(rec.date.formatted(date: .abbreviated, time: .shortened))")
                                            .font(.system(size: 10))
                                            .foregroundStyle(Color.white.opacity(0.44))
                                    }
                                    Spacer()
                                    Text("+" + ByteFormat.string(rec.reclaimedBytes))
                                        .font(.system(size: 12, weight: .semibold))
                                        .monospacedDigit()
                                        .foregroundStyle(Color(red: 0.35, green: 0.90, blue: 0.65))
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
            .liquidGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), tint: vm.themeID.secondaryAccent, fillOpacity: 0.20)
        }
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
                .tint(vm.themeID.accent)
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
