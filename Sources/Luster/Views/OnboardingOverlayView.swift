import AppKit
import LusterCore
import SwiftUI

/// Calm 3-step fresh-install onboarding sheet in Paper & Blackboard Studio style.
/// Always skippable via the top-right Skip button or Esc; never shown to upgrading users.
struct OnboardingOverlayView: View {
    let vm: LusterViewModel
    let palette: StudioPalette
    let onFinish: (_ rescan: Bool) -> Void

    @State private var step: Int = 0
    @State private var fdaJustGranted: Bool = false

    private let totalSteps = 3

    var body: some View {
        ZStack {
            Color.black.opacity(palette.isDark ? 0.56 : 0.24)
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {
                // Top Header: Brand Mark + Step Progress + Always-Visible Skip
                HStack(spacing: 10) {
                    StudioLusterMark(size: 18, color: palette.inkPrimary, gleamColor: palette.amber)
                    Text("Luster")
                        .font(.system(size: 16, design: .serif))
                        .foregroundStyle(palette.inkPrimary)

                    Text("·")
                        .foregroundStyle(palette.inkTertiary)

                    Text(String(format: "%02d / %02d", step + 1, totalSteps))
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .tracking(0.8)
                        .foregroundStyle(palette.inkTertiary)

                    Spacer()

                    Button {
                        onFinish(fdaJustGranted)
                    } label: {
                        Text("Skip")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .overlay(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .strokeBorder(palette.hairlineStrong, lineWidth: 0.8)
                            )
                    }
                    .buttonStyle(StudioTactileButtonStyle())
                    .keyboardShortcut(.cancelAction)
                    .help("Skip welcome setup (Esc)")
                }
                .padding(.horizontal, 24)
                .padding(.top, 20)
                .padding(.bottom, 14)

                // Precision 3-segment drafting step bar
                HStack(spacing: 5) {
                    ForEach(0..<totalSteps, id: \.self) { idx in
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                            .fill(idx <= step ? palette.amber : palette.hairline)
                            .frame(height: 2.5)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 18)

                Rectangle().fill(palette.hairline).frame(height: 0.85)

                // Active Step Content
                Group {
                    switch step {
                    case 0:
                        stepSurfaceChoice
                    case 1:
                        stepFullDiskAccess
                    default:
                        stepSafetyAndWorkflow
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 22)
                .frame(minHeight: 278, alignment: .topLeading)
                .animation(.easeOut(duration: 0.18), value: step)

                Rectangle().fill(palette.hairline).frame(height: 0.85)

                // Footer Navigation
                HStack(spacing: 10) {
                    if step > 0 {
                        Button {
                            withAnimation(.easeOut(duration: 0.16)) { step -= 1 }
                        } label: {
                            Text("Back")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(palette.inkSecondary)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 7)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(palette.hairlineStrong, lineWidth: 0.85)
                                )
                        }
                        .buttonStyle(StudioTactileButtonStyle())
                    } else {
                        Text("Press Esc anytime to skip")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(palette.inkTertiary)
                    }

                    Spacer()

                    if step < totalSteps - 1 {
                        Button {
                            withAnimation(.easeOut(duration: 0.16)) { step += 1 }
                        } label: {
                            HStack(spacing: 5) {
                                Text("Continue")
                                    .font(.system(size: 12, weight: .semibold))
                                Image(systemName: "arrow.right")
                                    .font(.system(size: 10, weight: .semibold))
                            }
                            .foregroundStyle(palette.ctaInk)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 7.5)
                            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(palette.ctaFill))
                        }
                        .buttonStyle(StudioTactileButtonStyle())
                        .keyboardShortcut(.defaultAction)
                    } else {
                        Button {
                            onFinish(fdaJustGranted)
                        } label: {
                            Text("Enter Luster")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(palette.ctaInk)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 7.5)
                                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(palette.ctaFill))
                        }
                        .buttonStyle(StudioTactileButtonStyle())
                        .keyboardShortcut(.defaultAction)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 15)
            }
            .frame(width: 544)
            .background(
                ZStack {
                    palette.surfaceElevated
                    StudioGrainOverlay(isDark: palette.isDark)
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(palette.hairlineStrong, lineWidth: 1.0)
            )
            .studioBorderBeam(
                active: true,
                enabled: vm.prefs.subtleMotionEnabled,
                cornerRadius: 11,
                tint: palette.amber.opacity(0.75),
                secondaryTint: palette.inkPrimary,
                lineWidth: 1.15,
                duration: 6.0
            )
            .shadow(color: Color.black.opacity(palette.isDark ? 0.56 : 0.18), radius: 28, y: 14)
        }
    }

    // MARK: - Step 1: Welcome & Live Surface Picker

    private var stepSurfaceChoice: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("WELCOME TO LUSTER")
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .tracking(1.3)
                    .foregroundStyle(palette.amber)
                Text("Calm Mac care, built for speed.")
                    .font(.system(size: 26, design: .serif))
                    .foregroundStyle(palette.inkPrimary)
                Text("Choose your studio surface — you can switch anytime with ⌥⌘T.")
                    .font(.system(size: 12, design: .serif))
                    .italic()
                    .foregroundStyle(palette.inkSecondary)
            }

            HStack(spacing: 10) {
                systemSplitSurfaceCard

                surfaceCard(
                    mode: .blackboard,
                    title: "Blackboard",
                    detail: "Mineral slate & chalk",
                    bg: Color(red: 0.090, green: 0.102, blue: 0.098),
                    rail: Color(red: 0.071, green: 0.082, blue: 0.078),
                    ink: Color(red: 0.941, green: 0.925, blue: 0.890),
                    accent: Color(red: 0.898, green: 0.710, blue: 0.404)
                )

                surfaceCard(
                    mode: .paper,
                    title: "Archival Paper",
                    detail: "Cotton & charcoal",
                    bg: Color(red: 0.969, green: 0.957, blue: 0.929),
                    rail: Color(red: 0.937, green: 0.925, blue: 0.890),
                    ink: Color(red: 0.102, green: 0.098, blue: 0.090),
                    accent: Color(red: 0.706, green: 0.510, blue: 0.165)
                )
            }

            VStack(spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 1.5) {
                        Text("Translucent Window Surface")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(palette.inkPrimary)
                        Text("Soft behind-window macOS vibrancy through Blackboard or Paper")
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.inkSecondary)
                    }
                    Spacer()
                    Toggle("", isOn: Bindable(vm.prefs).isTranslucentGlass)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .tint(palette.sage)
                }

                if vm.prefs.isTranslucentGlass {
                    StudioDraftingSlider(
                        title: "Translucency",
                        value: Bindable(vm.prefs).translucencyLevel,
                        palette: palette,
                        defaultValue: 1.0,
                        compact: true
                    )
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .padding(.top, 2)
            .animation(.easeOut(duration: 0.16), value: vm.prefs.isTranslucentGlass)
        }
    }

    private var systemSplitSurfaceCard: some View {
        let active = vm.prefs.surfaceMode == .system
        let darkBg = Color(red: 0.090, green: 0.102, blue: 0.098)
        let darkInk = Color(red: 0.941, green: 0.925, blue: 0.890)
        let darkAccent = Color(red: 0.898, green: 0.710, blue: 0.404)
        let lightBg = Color(red: 0.969, green: 0.957, blue: 0.929)
        let lightInk = Color(red: 0.102, green: 0.098, blue: 0.090)
        let lightAccent = Color(red: 0.706, green: 0.510, blue: 0.165)

        return Button {
            vm.prefs.surfaceMode = .system
        } label: {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 5) {
                        Circle().fill(darkAccent).frame(width: 5, height: 5)
                        RoundedRectangle(cornerRadius: 1).fill(darkInk.opacity(0.65)).frame(width: 28, height: 3.5)
                        RoundedRectangle(cornerRadius: 1).fill(darkInk.opacity(0.24)).frame(width: 22, height: 2.5)
                        Spacer()
                    }
                    .padding(7)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .background(darkBg)

                    Rectangle().fill(palette.hairlineStrong).frame(width: 0.75)

                    VStack(alignment: .leading, spacing: 5) {
                        Circle().fill(lightAccent).frame(width: 5, height: 5)
                        RoundedRectangle(cornerRadius: 1).fill(lightInk.opacity(0.65)).frame(width: 28, height: 3.5)
                        RoundedRectangle(cornerRadius: 1).fill(lightInk.opacity(0.24)).frame(width: 22, height: 2.5)
                        Spacer()
                    }
                    .padding(7)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .background(lightBg)
                }
                .frame(height: 68)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(palette.hairlineStrong, lineWidth: 0.75))

                HStack {
                    VStack(alignment: .leading, spacing: 1.5) {
                        Text("Match macOS")
                            .font(.system(size: 12, weight: active ? .semibold : .medium))
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                        Text("Auto Light / Dark")
                            .font(.system(size: 10))
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 2)
                    Image(systemName: active ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 13))
                        .foregroundStyle(active ? palette.amber : palette.inkTertiary)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(active ? palette.surfaceSubtle : Color.clear)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(active ? palette.inkPrimary : palette.hairline, lineWidth: active ? 1.25 : 0.8)
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private func surfaceCard(
        mode: LusterSurfaceMode,
        title: String,
        detail: String,
        bg: Color,
        rail: Color,
        ink: Color,
        accent: Color
    ) -> some View {
        let active = vm.prefs.surfaceMode == mode
        return Button {
            vm.prefs.surfaceMode = mode
        } label: {
            VStack(alignment: .leading, spacing: 9) {
                // Mini studio window mockup
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 5) {
                        Circle().fill(accent).frame(width: 5, height: 5)
                        RoundedRectangle(cornerRadius: 1).fill(ink.opacity(0.45)).frame(width: 18, height: 2.5)
                        RoundedRectangle(cornerRadius: 1).fill(ink.opacity(0.22)).frame(width: 15, height: 2.5)
                        RoundedRectangle(cornerRadius: 1).fill(ink.opacity(0.22)).frame(width: 13, height: 2.5)
                        Spacer()
                    }
                    .padding(6)
                    .frame(width: 34, alignment: .leading)
                    .background(rail)

                    Rectangle().fill(ink.opacity(0.12)).frame(width: 0.7)

                    VStack(alignment: .leading, spacing: 5) {
                        RoundedRectangle(cornerRadius: 1).fill(ink.opacity(0.75)).frame(width: 36, height: 5.5)
                        HStack(spacing: 2) {
                            RoundedRectangle(cornerRadius: 1).fill(accent).frame(width: 36, height: 3.5)
                            RoundedRectangle(cornerRadius: 1).fill(ink.opacity(0.18)).frame(maxWidth: .infinity, maxHeight: 3.5)
                        }
                        Spacer()
                        RoundedRectangle(cornerRadius: 1).fill(ink.opacity(0.14)).frame(height: 0.7)
                        RoundedRectangle(cornerRadius: 1).fill(ink.opacity(0.28)).frame(width: 52, height: 3)
                        RoundedRectangle(cornerRadius: 1).fill(ink.opacity(0.14)).frame(height: 0.7)
                    }
                    .padding(7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(bg)
                }
                .frame(height: 68)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(ink.opacity(0.16), lineWidth: 0.75))

                HStack {
                    VStack(alignment: .leading, spacing: 1.5) {
                        Text(title)
                            .font(.system(size: 12, weight: active ? .semibold : .medium))
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                        Text(detail)
                            .font(.system(size: 10))
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 2)
                    Image(systemName: active ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 13))
                        .foregroundStyle(active ? palette.amber : palette.inkTertiary)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(active ? palette.surfaceSubtle : Color.clear)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(active ? palette.inkPrimary : palette.hairline, lineWidth: active ? 1.25 : 0.85)
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Step 2: Optional Full Disk Access

    private var stepFullDiskAccess: some View {
        let granted = vm.cleanup.hasFullDiskAccess

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("PERMISSIONS · OPTIONAL")
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .tracking(1.3)
                        .foregroundStyle(granted ? palette.sage : palette.amber)
                    Text("Unlock Full Disk Access")
                        .font(.system(size: 26, design: .serif))
                        .foregroundStyle(palette.inkPrimary)
                    Text("100% local on your Mac. You can skip this and grant it anytime later.")
                        .font(.system(size: 12, design: .serif))
                        .italic()
                        .foregroundStyle(palette.inkSecondary)
                }
                Spacer()
                StudioStampBadge(
                    text: granted ? "GRANTED" : "OPTIONAL",
                    tint: granted ? palette.sage : palette.amber
                )
            }

            VStack(spacing: 0) {
                fdaFeatureRow(icon: "safari", title: "Safari & Mail Caches", detail: "Inspect protected browser and Mail download caches safely")
                Rectangle().fill(palette.hairline).frame(height: 0.75)
                fdaFeatureRow(icon: "trash", title: "Accurate ~/.Trash Sizing", detail: "Read live Trash totals and support instant ⌘Z Undo restore")
                Rectangle().fill(palette.hairline).frame(height: 0.75)
                fdaFeatureRow(icon: "square.grid.2x2", title: "App Containers & Leftovers", detail: "Surface orphaned app support files inside ~/Library/Containers")
            }
            .padding(.horizontal, 12)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(palette.surfaceSubtle)
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(palette.hairline, lineWidth: 0.8))
            )

            HStack(spacing: 10) {
                Button {
                    vm.openFullDiskAccessSettings()
                } label: {
                    Label("Open Privacy Settings", systemImage: "lock.shield")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(granted ? palette.inkPrimary : palette.ctaInk)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(granted ? Color.clear : palette.ctaFill)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(granted ? palette.hairlineStrong : palette.ctaFill, lineWidth: 0.85)
                                )
                        )
                }
                .buttonStyle(StudioTactileButtonStyle())

                Button {
                    vm.cleanup.refreshFullDiskAccessStatus()
                    if vm.cleanup.hasFullDiskAccess {
                        fdaJustGranted = true
                        vm.showBanner("Full Disk Access verified")
                    } else {
                        vm.showBanner("Not enabled yet — toggle Luster on in Privacy & Security")
                    }
                } label: {
                    Text(granted ? "Verified ✓" : "Re-check Status")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(granted ? palette.sage : palette.inkPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(granted ? palette.sage.opacity(0.6) : palette.hairlineStrong, lineWidth: 0.85)
                        )
                }
                .buttonStyle(StudioTactileButtonStyle())

                Spacer()
            }
        }
    }

    private func fdaFeatureRow(icon: String, title: String, detail: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .foregroundStyle(palette.inkSecondary)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.inkPrimary)
                Text(detail)
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.inkSecondary)
            }
            Spacer()
        }
        .padding(.vertical, 9)
    }

    // MARK: - Step 3: Safety Defaults, Dev Roots & Shortcuts

    private var stepSafetyAndWorkflow: some View {
        VStack(alignment: .leading, spacing: 15) {
            VStack(alignment: .leading, spacing: 4) {
                Text("SAFETY & WORKFLOW")
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .tracking(1.3)
                    .foregroundStyle(palette.sage)
                Text("You’re always in control.")
                    .font(.system(size: 26, design: .serif))
                    .foregroundStyle(palette.inkPrimary)
                Text("Risky items stay opt-in. Docker, Local LLMs, and project folders are scanned locally.")
                    .font(.system(size: 12, design: .serif))
                    .italic()
                    .foregroundStyle(palette.inkSecondary)
            }

            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 1.5) {
                        Text("Safe Trash-First Cleaning + ⌘Z Undo")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(palette.inkPrimary)
                        Text("Moves cleaned files to Trash so you can restore instantly if needed")
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.inkSecondary)
                    }
                    Spacer()
                    Toggle("", isOn: Bindable(vm.prefs).moveToTrashOnly)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .tint(palette.sage)
                }
                .padding(.vertical, 10)

                Rectangle().fill(palette.hairline).frame(height: 0.75)

                HStack {
                    VStack(alignment: .leading, spacing: 1.5) {
                        Text("Developer Project Folders (\(vm.prefs.projectRoots.count))")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(palette.inkPrimary)
                        Text(
                            vm.prefs.projectRoots.isEmpty
                                ? "Optional: add folders to scan for idle .build, target & node_modules"
                                : vm.prefs.projectRoots.prefix(2).map(ByteFormat.abbreviateHome).joined(separator: " · ")
                        )
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    }
                    Spacer()
                    Button {
                        pickProjectRoot()
                    } label: {
                        Text("+ Add Folder")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(palette.inkPrimary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4.5)
                            .overlay(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .strokeBorder(palette.hairlineStrong, lineWidth: 0.8)
                            )
                    }
                    .buttonStyle(StudioTactileButtonStyle())
                }
                .padding(.vertical, 10)
            }
            .padding(.horizontal, 12)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(palette.surfaceSubtle)
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(palette.hairline, lineWidth: 0.8))
            )

            // Crisp Keyboard Shortcuts Strip
            HStack(spacing: 14) {
                shortcutPill("⌘K", label: "Commands")
                shortcutPill("⌥⌘T", label: "Paper / Blackboard")
                shortcutPill("⌘\\", label: "Sidebar")
                shortcutPill("Space", label: "Quick Look")
                Spacer()
            }
            .padding(.top, 2)
        }
    }

    private func shortcutPill(_ key: String, label: String) -> some View {
        HStack(spacing: 5) {
            Text(key)
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(palette.hairlineStrong, lineWidth: 0.75))
            Text(label)
                .font(.system(size: 10.5))
                .foregroundStyle(palette.inkSecondary)
        }
    }

    private func pickProjectRoot() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = "Choose a developer project folder for Luster Dev Junk scanning"
        if panel.runModal() == .OK, let url = panel.url {
            vm.prefs.addProjectRoot(url.path)
            vm.showBanner("Added \(url.lastPathComponent) to Developer Project Folders")
        }
    }
}
