# Luster — Design & Architecture Document

> *Calm things, carefully made.* — Atelier Astra  
> **Applies to:** Luster v3.1+ (`macOS 14.0+`, Universal `arm64` + `x86_64`, Pure Swift 6)  
> **Repositories:** [atelier-astra/luster](https://github.com/atelier-astra/luster) · [atelier-astra/homebrew-tap](https://github.com/atelier-astra/homebrew-tap)  
> **Design System:** [atelier-astra/design-system](https://github.com/atelier-astra/design-system) *(canonical shared Atelier Astra tokens, macOS/web rules & motion spec)*  
> **Website:** [atelier-astra.github.io/luster](https://atelier-astra.github.io/luster/)

This document is the canonical design, engineering, safety, and release reference for **Luster**. Refer to it before adding new features, UI panels, scanners, animations, or website updates so the app remains cohesive, restrained, and fast.

---

## 1. Product Philosophy & Non-Goals

Luster is a native macOS storage cleaner, spatial disk analyzer, developer artifact pruner, app uninstaller, and live system/port monitor designed as a **calm, tactile physical instrument** rather than a noisy utility.

### Core Principles
1. **Material Restraint (Paper & Blackboard):** Two cohesive physical surfaces — **Archival Drafting Paper** (Light) and **Matte Blackboard** (Dark) — using flat hairline-ruled ledgers instead of nested card boxes, neon gradients, or heavy drop shadows.
2. **Zero Scareware:** Never manufacture fake "health scores", alarming red warnings for normal caches, or upsell nags. Surface only real measured bytes and real system metrics.
3. **Safety by Construction:** Trash-first defaults with exact-path **`⌘Z` Undo**, running-app cache guards, Apple system daemon protection, explicit opt-in for high-impact deletions, and zero remote/production cluster mutations.
4. **Native Darwin Speed & 0% Idle CPU:** Pure Swift 6 (`swiftLanguageModes: [.v6]`), `getattrlistbulk(2)` multi-core APFS walking, in-process `libproc` process & TCP socket inspection (zero `/bin/ps` or `/usr/sbin/lsof` forks), and zero idle animation timers.
5. **Zero Telemetry & Zero Subscriptions:** 100% offline, open-source MIT, single ad-hoc signed Universal `.app` bundle distributed via GitHub Releases and Homebrew Cask.

### Explicit Non-Goals
- No Electron, WebViews, or background privileged helper daemons (`launchd` root helpers).
- No remote/production Kubernetes management (only local, opt-in disk cache paths).
- No glossy WebGL/chrome liquid-metal shaders that fight the matte drafting-paper/chalkboard craft.

---

## 2. Brand Identity (M2 Minimal Mark)

All four brand surfaces share one unified minimal vector mark (**M2 — Matte Blackboard + Ochre Gleam**): an open ~290° storage ring leaving a top-right aperture inhabited by a crisp four-point Luster gleam star.

| Surface | Implementation | Specification |
| :--- | :--- | :--- |
| **macOS Dock Icon** | [generate_icon.swift](Scripts/generate_icon.swift) | macOS squircle (`cr = 0.225 × side`), matte mineral slate `#181B1A`, warm chalk open ring `#F0ECE3`, ochre star `#E5B567`. Generates full Retina `AppIcon.icns`. |
| **Sidebar & Toast Mark** | `StudioLusterMark` ([LiquidGlassStyle.swift](Sources/Luster/Views/LiquidGlassStyle.swift)) | Pure SwiftUI vector path matching M2 geometry, tinted dynamically with `palette.inkPrimary` + `palette.amber` gleam. |
| **macOS Menu Bar Icon** | `LusterMenuBarIcon.templateImage` | Custom Retina NSImage template (`isTemplate = true`) so macOS adapts monochrome contrast automatically across light/dark menu bars. |
| **Web Favicon & Header** | [docs/index.html](docs/index.html) | Inline SVG using the exact M2 ring + ochre gleam geometry (`viewBox="0 0 40 40"`). |

---

## 3. Visual Design System (`StudioPalette`)

Defined in [LiquidGlassStyle.swift](Sources/Luster/Views/LiquidGlassStyle.swift). Every view receives a resolved `StudioPalette` so Light and Dark appearances remain balanced without ad-hoc color overrides.

### 3.1 Color Tokens

| Semantic Token | Archival Paper (Light) | Matte Blackboard (Dark) | Usage |
| :--- | :--- | :--- | :--- |
| `canvas` | `#F7F4ED` (`0.969, 0.957, 0.929`) | `#171A19` (`0.090, 0.102, 0.098`) | Primary content surface |
| `sidebar` | `#EFECE3` (`0.937, 0.925, 0.890`) | `#121514` (`0.071, 0.082, 0.078`) | Left navigation rail |
| `surfaceElevated` | `#FCFBF7` (`0.988, 0.984, 0.969`) | `#1E2220` (`0.118, 0.133, 0.125`) | Modals, `⌘K` palette, pills, toasts |
| `surfaceSubtle` | `#1A1917` @ `4.0%` | `#F0ECE3` @ `4.2%` | Joined index strips, hover rows, input wells |
| `surfaceHover` | `#1A1917` @ `6.2%` | `#F0ECE3` @ `6.8%` | Active selected rows |
| `hairline` | `#DFD9CC` | `#F0ECE3` @ `11%` | 0.75–1.0pt section & ledger rules |
| `hairlineStrong` | `#C3BCAE` | `#F0ECE3` @ `24%` | Segmented controls, outlined buttons |
| `inkPrimary` | `#1A1917` (Charcoal Ink) | `#F0ECE3` (Warm Chalk) | Primary titles, numerals, body text |
| `inkSecondary` | `#6B655C` (Warm Stone) | `#9B9F97` (Chalk Dust) | Subtitles, secondary values |
| `inkTertiary` | `#968F83` | `#6C716A` | Micro-eyebrows, timestamps, disabled labels |
| `ctaFill` / `ctaInk` | `#1D1C1A` / `#F7F4ED` | `#F0ECE3` / `#151817` | Primary solid buttons & active tabs |
| `amber` | `#B4822A` (Drafting Ochre) | `#E5B567` (Chalk Ochre) | Signature accent, reclaimable bytes, LAN badges |
| `sage` | `#446E51` (Forest Sage) | `#86B891` (Sage Chalk) | Healthy vitals, running status, lifetime freed |
| `terracotta` | `#C25236` (Vermilion Clay) | `#DF7A63` (Terracotta Chalk) | Destructive actions, Trash, critical pressure |
| `slate` | `#4D6B7D` | `#87ABC2` | Docker badges, Network I/O, app memory |
| `plum` | `#7A5C8A` | `#B799C9` | Podman badges, compressed memory |

### 3.2 Space Lens Treemap Swatches
Six muted, non-saturated paper-cut / dusty-chalk block fills (`palette.treemapFill(index:)`) cycle across squarified tiles with subtle `10–14%` ink hairline borders (`treemapBorder`) and crisp `inkPrimary` border lift on hover.

### 3.3 Adaptive Surface & Translucency Defaults
Fresh installs default to:
- **`surfaceMode = .system` (Match macOS):** Archival Paper in Light Mode, Matte Blackboard in Dark Mode (`⌥⌘T` overrides immediately between Paper & Blackboard).
- **`isTranslucentGlass = true` & `translucencyLevel = 1.0` (100% Frosted):** Uses `NSVisualEffectView` (`blendingMode = .behindWindow`, `.underWindowBackground` for main canvas, `.sidebar` for left rail) tinted by `palette.canvas` / `palette.sidebar` opacity curves adjusted live via `StudioDraftingSlider` (`0%` Matte → `100%` Frosted):
  - **Dark Canvas Opacity:** `max(0.14, 0.96 - 0.80 × level)` (`0.16` at 100%)
  - **Dark Sidebar Opacity:** `max(0.08, 0.90 - 0.80 × level)` (`0.10` at 100%)
  - **Light Canvas Opacity:** `max(0.22, 0.96 - 0.72 × level)` (`0.24` at 100%)
  - **Light Sidebar Opacity:** `max(0.16, 0.92 - 0.74 × level)` (`0.18` at 100%)
- **`isSidebarCollapsed = true`:** Starts in the sleek **74pt centered icon rail** (expands smoothly to **204pt** via `⌘\` or sidebar toggle; user choice persists in `UserDefaults`).

### 3.4 Typography Hierarchy
- **Hero Readouts & Module Titles:** System Serif (`.design(.serif)`), `26–40pt`, regular weight, `.monospacedDigit()` on live figures.
- **Editorial Subtitles & Empty States:** System Serif Italic, `12–13.5pt`, `inkSecondary` / `inkTertiary`.
- **Body & Ledger Rows:** System Sans (`SF Pro`), `11.5–13pt`, `.medium` / `.regular`.
- **Eyebrows, Badges, Metrics & Paths:** Monospaced (`.design(.monospaced)`), `8–11.5pt`, uppercase eyebrows tracked `1.0–1.4pt`.

### 3.5 Mandatory macOS Chrome Conventions
- **Hidden Scrollbar Gutters:** Always use `ScrollView(showsIndicators: false)` across all scrollable views to prevent legacy boxed macOS scrollbar tracks when an external mouse is connected.
- **No System Blue Focus Rings:** Always pair `.focusable()` containers and inline `.textFieldStyle(.plain)` inputs with `.focusEffectDisabled()`.
- **Flat Hairline Ledgers:** Use `0.75–1.0pt` `palette.hairline` dividers and `.studioLedgerRow(palette:)` hover tints instead of stacked cards.
- **Procedural Grain:** `StudioGrainOverlay` renders a deterministic static mineral/cotton grain texture once (`0%` idle CPU).
- **Unified Formatting (`ByteFormat`):**
  - Disk/file sizes: SI base-1000 (`style: .file`), `≥` prefix when truncated.
  - Physical RAM breakdown: Binary base-1024 GiB (`style: .memory`) so App + Wired + Compressed + Available sums accurately to 16 GB / 32 GB.

---

## 4. Motion & Micro-Interaction Spec (`StudioMotion.swift`)

Inspired by restrained kinetic craft (`libraries.dev/orbs`, `libraries.dev/img-fx`, `beam`), implemented in pure SwiftUI with a **strict `0%` idle CPU contract**: every `TimelineView` unmounts completely when idle or when `subtleMotionEnabled == false` or `accessibilityReduceMotion == true`.

| Component | Purpose | CPU / Lifecycle Rule |
| :--- | :--- | :--- |
| `StudioOrbIndicator` & `StudioOrbPill` | Replaces generic `ProgressView()` with 3D projected Fibonacci particle (`working`), geodesic constellation (`scanning`), and contracting ochre orbital (`cleaning`) spheres. | 45fps `TimelineView` only while mounted inside active scan/clean state. |
| `StudioMosaicLoader` | Full-panel stepped "Mechanic" pixel-mosaic canvas with radial vignette + centered `StudioOrbPill` while Space Lens, Apps, or Duplicates perform initial scans. | 30fps `TimelineView` only while `isScanning && items.isEmpty`. |
| `StudioTileMosaicOverlay` | Per-tile pixel-mosaic shimmer inside each Space Lens Treemap block that dissolves staggered tile-by-tile on scan completion / drill-down. | Unmounts completely at `720 ms` (`tileRevealStart = nil`) -> `0%` idle CPU. |
| `StudioBorderBeamModifier` | Whisper-thin traveling ochre/sage light beam tracing the 1px border of an actively running button, toolbar strip, drop zone, or `⌘K` palette. | 60fps `TimelineView` only when `active && enabled && !reduceMotion`. |
| `.studioNumericRoll` | `.contentTransition(.numericText())` + `.snappy(duration: 0.24)` on hero byte figures and CPU/Memory percentages. | Event-driven SwiftUI transition only. |
| `StudioTactileButtonStyle` | Subtle `0.982` press scale + `0.18s` spring response for tactile ink/chalk controls. | Interaction-only. |

---

## 5. Window Shell & Five Studio Modules

### 5.1 Shell Architecture (`MainView.swift`)
- Minimum window size: `960 × 640`, default `1000 × 700`, `.windowStyle(.hiddenTitleBar)`, `titlebarAppearsTransparent = true`, `isMovableByWindowBackground = true`.
- **Left Rail:** `74pt` compact centered icon rail (default) ↔ `204pt` full rail (`⌘\`). Collapsed header stacks `StudioLusterMark` and `sidebar.left` cleanly on the `x = 37pt` centerline below macOS traffic lights, separated by a `24pt` hairline.
- **Global Overlays:**
  - **Command Palette (`⌘K`):** Keyboard-driven fuzzy search across all 5 modules, Active Ports, scans, Docker/Podman/LLM pruners, maintenance tasks, surfaces, motion toggle, sidebar toggle, and onboarding replay.
  - **Welcome Onboarding:** Upgrade-safe 3-step overlay (1: Live Match macOS / Blackboard / Paper picker + Translucency slider; 2: Optional Full Disk Access setup; 3: Trash-first safety, Dev Roots & shortcuts). Always skippable via `Skip` or `Esc`. Existing `preferences.json` upgrades decode `hasCompletedOnboarding = true` automatically.
  - **Drag-and-Drop Overlay:** Dropping `.app` bundles opens Apps Uninstaller; dropping any folder opens Space Lens directly on that path.
  - **Bottom Toast:** Shows action outcomes and a 7.5s **`Undo (⌘Z)`** button whenever files are moved to Trash.

### 5.2 Module Contracts

1. **Smart Care (`⌘1`, [SmartCareView.swift](Sources/Luster/Views/SmartCareView.swift))**
   - Editorial serif hero (`heroDisplayBytes`) + `DraftingRulerMeter` + inline stats (`FREE DISK`, `FOUND`, `PURGEABLE`, `LIFETIME FREED`).
   - **Live Mac Vitals Index Strip:** Joined 4-cell clickable bar (`CPU & Thermal`, `Memory Pressure`, `Active Ports`, `Trash Bin / APFS Purgeable`).
   - **8 Progressive Categories (`streamSmartCare`):** `User App Caches`, `Browser & Web Caches`, `App & System Logs`, `Crash & Diagnostic Reports`, `Thumbnails & Previews`, `Trash Bin` (opt-in), `Old Installers (>14d)` (opt-in), `iOS & iPadOS Backups` (opt-in, reads friendly device name & iOS version from `Info.plist`).
   - **Studio Care Opportunities:** Cross-module actionable ledger (Full Disk Access if needed, Developer Junk/Containers/LLMs, Space Lens & Duplicates, Apps/Leftovers/Launch Agents).
   - **Bottom 2-Column Split:** `Recent Cleanups` ledger + `Everyday Quick Tunes` (`Flush DNS`, `Reset QuickLook`, `APFS Snapshots Timeline`).

2. **Space Lens (`⌘2`, [SpaceLensView.swift](Sources/Luster/Views/SpaceLensView.swift))**
   - Default mode: **Squarified Treemap** (`TreemapLayout`, Bruls/Huizing/van Wijk algorithm, max 16 primary tiles + `Other (N)` bucket), paired with **List** and **Duplicates** modes + right-hand **Large Files (`>50 MB`)** ledger.
   - **Critical Layout Contract:** Treemap tiles MUST use `.frame(width:height:)`, `.contentShape(...)`, `.onHover`, `.contextMenu`, `.help` **before** `.offset(x: insetRect.minX, y: insetRect.minY)` inside a bounded `ZStack(alignment: .topLeading)`. **Never** use `.position(x:y:)` on treemap tiles (SwiftUI's `.position` expands hit bounds to the entire canvas and steals clicks from sibling tiles).
   - Clicking a folder tile drills straight into sub-items (`⌘[` / `⌘]` Back/Forward cached); clicking a file opens `QuickLookCoordinator` (`Space`); clicking `Other (N)` switches to List view.

3. **Developer Junk (`⌘3`, [SmartCareView.swift](Sources/Luster/Views/SmartCareView.swift))**
   - **Joined Toolchain Strip:** `Prune Dead Simulators`, `Homebrew Cleanup`, `pnpm Store Prune`, `Prune Dead Docker`, `Prune Dead Podman` (shown when Podman CLI is present), plus `Dead Local LLMs` quick-prune cell when dead LLM blobs exist.
   - **Unified Container Inspectors (`DockerOverview` + `ContainerEngineKind`):** Supports **Docker** (Docker Desktop, OrbStack, Colima, Rancher Desktop) and **Podman / Podman Desktop** side-by-side (`slate` badge for Docker, `plum` badge for Podman), including **Podman Machines** (`podman machine list --format json` with physical APFS block sizing, surfaced even when VMs are stopped, with confirmation-gated `podman machine rm -f`).
   - **Local LLM Inspector (`LocalLLMService`):** Native Ollama OCI manifest blob graph (safely prunes unreferenced orphan blobs & `*-partial` pulls while preserving shared base layers), HuggingFace/MLX `.incomplete` files & repos, plus LM Studio, Jan, and GPT4All GGUF weights.
   - **Xcode Simulator Runtimes (`simctl`), 9 Dev Categories & Quiet Local K8s Caches:** Scans `DerivedData`, DeviceSupport, CoreSimulator, SwiftPM/Clang, Homebrew, npm/pnpm/Yarn/Bun/CocoaPods, pip/uv/Gradle/Cargo/Pub/Go, AI & Container VMs (Docker, Podman Machine, OrbStack, Minikube cache/machines, Helm, kubectl cache, Lima, Rancher Desktop, Android AVD), and configurable **Project Build Folders** with **Select Idle >30d**.

4. **Apps, Leftovers & Launch Agents (`⌘4`, [AppsManagerView.swift](Sources/Luster/Views/AppsManagerView.swift))**
   - Split-pane deduplicated `.app` uninstaller (`⌘F` search, sort by Size/Name/Modified, Spotlight `MDItem` fast sizing), Bundle-vs-Data `DraftingRulerMeter`, per-artifact Library checkboxes, **Reset Data**, running-app Quit controls, **Orphaned Leftovers** scanner, and `~/Library/LaunchAgents` `launchctl` toggle/bootout manager.

5. **Live Monitor, Active Ports & Menu Bar (`⌘5`, [SystemMonitorView.swift](Sources/Luster/Views/SystemMonitorView.swift))**
   - **Top 3-Column Band:** Mach CPU Oscilloscope (25/50/75% dashed grid), Activity Monitor–aligned Memory Pressure (`Normal` / `Elevated` / `Critical`) + GiB ruler, APFS Storage & Hardware Health (Thermal, Uptime, Battery, OS).
   - **Middle Strip:** Real-time `getifaddrs` Network I/O & IOKit Block Storage Disk I/O sparklines.
   - **Bottom Split:**
     - Left: 3-tab **`CPU | Memory | Ports (N)`** ledger. `Ports` uses in-process Darwin `libproc` (`PROC_PIDLISTFDS` + `PROC_PIDFDSOCKETINFO`, ~2 ms) with `:port` badges, service hints (`Vite`, `Ollama`, `Postgres`, `Redis`, `Web / Next`, etc.), amber `LAN` exposure stamps, inline filter bar, Open in Browser, Copy `localhost:<port>`, and guarded Stop (`SIGTERM`) / confirmation-gated Force Kill (`SIGKILL`).
     - Right: **Quick Maintenance** (`Empty Trash`, `Flush DNS`, `Reset QuickLook`, `Refresh Open With`, `APFS Snapshots Timeline` sheet with safe `tmutil thinlocalsnapshots`).
   - **Menu Bar Companion (`LusterApp.swift` + `MenuBarPopoverView.swift`):** Modes: `Free Disk` (default), `CPU Load`, `Memory %`, `Disk + CPU`, `Network Speed`, `Icon Only`; Launch at Login (`SMAppService`); max-once-per-day health alerts.

---

## 6. Software Architecture & Performance Engine

```mermaid
flowchart LR
    subgraph UI["Luster (SwiftUI + AppKit Executable)"]
        MainView --> SmartCare["SmartCareView (Smart Care & Dev Junk)"]
        MainView --> SpaceLens["SpaceLensView (Treemap / List / Dups)"]
        MainView --> AppsView["AppsManagerView"]
        MainView --> MonitorView["SystemMonitorView (CPU / Mem / Ports)"]
        MainView --> Chrome["CommandPalette · Onboarding · MenuBarPopover"]
    end

    subgraph State["LusterCore State (@Observable @MainActor)"]
        VM["LusterViewModel (Coordinator + Undo)"]
        VM --> Prefs["PreferencesStore"]
        VM --> Cleanup["CleanupStore"]
        VM --> Lens["SpaceLensStore"]
        VM --> Apps["AppsStore"]
        VM --> Tel["TelemetryStore"]
    end

    subgraph Engines["LusterCore Native Engines (Sendable)"]
        Walker["DarwinFastWalker (getattrlistbulk + fts fallback)"]
        Scanner["SystemScanner + DuplicateScanner (CryptoKit)"]
        SysTel["SystemTelemetry (Mach / IOKit / libproc)"]
        Tool["DevToolchainService (Docker / Podman / simctl / brew)"]
        LLM["LocalLLMService (Ollama OCI / HF / GGUF)"]
    end

    UI --> VM
    Cleanup --> Scanner
    Cleanup --> Tool
    Cleanup --> LLM
    Lens --> Walker
    Lens --> Scanner
    Apps --> Scanner
    Tel --> SysTel
```

### Key Performance Benchmarks (Apple M4 APFS)
- **Multi-core `getattrlistbulk(2)` APFS Walker (`DarwinFastWalker`):** ~220 ms across ~110k files / 14 GB (**~2.8× faster** than single-threaded `fts_open`), with bit-for-bit hardlink inode deduplication, iCloud `SF_DATALESS` (`0x40000000`) filtering, bounded work-stealing (`≤ 6` workers), and automatic `fts_open` fallback on non-APFS volumes.
- **In-Process `libproc` Telemetry (`SystemTelemetry`):**
  - `readTopProcesses`: **~2.2 ms** (zero `/bin/ps` fork)
  - `readListeningPorts`: **~2.0–2.9 ms** across ~28 live TCP listeners (zero `/usr/sbin/lsof` fork)
- **Parallel Large-File Finder (`>= 50 MB`):** **~130–160 ms** across `~`.
- **Parallel CryptoKit SHA-256 Duplicate Finder:** 3-stage pipeline (size bucket → 4 KB head+tail fingerprint → full SHA-256 across up to 6 concurrent workers, skipping hardlinks).

---

## 7. Safety & Persistence Invariants

1. **Protected Directory Roots (`SystemScanner.cleanItems`):** Refuses deletion of `/`, `~`, `~/Library`, `~/Library/Caches`, `~/Library/Logs`, `~/Library/Logs/DiagnosticReports`, `~/Library/Saved Application State`, `~/Library/Application Support`, `~/Library/Application Support/MobileSync`, `~/Library/Application Support/MobileSync/Backup`, `~/.Trash`, and `~/Downloads`.
2. **Protected Caches & Running Apps:** Never selects caches matching `protectedCachePrefixes` (`CloudKit`, `Spotlight`, `SiriTTS`, `GeoServices`, `intelligenceflow`, etc.), and auto-deselects caches belonging to currently running apps (`APP IS CURRENTLY RUNNING` badge).
3. **Protected Processes (`SystemTelemetry.isProtectedProcess`):** Refuses termination of PID `≤ 1`, Luster's own PID, other UIDs (`pbi_uid != getuid()`), executables under `/System/Library/CoreServices/` or `/usr/libexec/`, and 37 critical macOS daemons (`launchd`, `WindowServer`, `Finder`, `Dock`, `ControlCenter`, `loginwindow`, etc.).
4. **Opt-In Risky Categories:** `trashBin`, `oldInstallers`, `iosBackups`, `xcodeDeviceSupport`, `aiAndContainerCaches`, `projectBuildArtifacts`, Docker/Podman volumes, and Podman Machines always default to unselected or require explicit confirmation alerts.
5. **Never Clean Exclusions:** Stored normalized in `~/Library/Application Support/Luster/preferences.json`; filtered consistently across Smart Care, Dev Junk, and Orphaned Leftovers.
6. **Accurate Accounting:** `totalReclaimedAllTime` only increments on permanent frees (emptying Trash, Docker/Podman/simulator prunes, permanent delete); Trash moves track separately in `totalTrashedAllTime` so space is never double-counted.
7. **Automated Capture Isolation:** Both `--export-screenshots` and `--record-promo` disable `PreferencesStore` and `UserDefaults` writes so running marketing captures never mutates a developer's personal settings.

---

## 8. Website (`docs/`), Marketing Capture & Release Runbook

### 8.1 Website Design (`docs/`)
- Deployed via GitHub Pages from `main /docs` at **https://atelier-astra.github.io/luster/**.
- **Light-First Minimalist Archival Paper Aesthetic:** Defaults to `#FAF8F4` paper canvas, `#FFFFFF` flat hairline sheets, `#191918` ink, `#AD7C24` ochre accent, generous whitespace, zero 3D tilt or heavy drop shadows, with an optional `Blackboard` toggle in the sticky header.
- Features an interactive 5-module tab showcase (`Smart Care`, `Space Lens`, `Developer Junk`, `Apps & Leftovers`, `Monitor & Ports`) switching between paired Paper & Blackboard Retina screenshots, a clean 6-card spec grid, side-by-side dual surface showcase, embedded 1080p walkthrough video (`docs/media/luster-demo.mp4`), and copyable Homebrew + direct DMG links.

### 8.2 Automated Retina Capture Commands
```bash
# Export all 13 Retina Paper + Blackboard screenshots into docs/screenshots/
./build/Luster.app/Contents/MacOS/Luster --export-screenshots docs/screenshots

# Record a live choreographed 1920x1080 30fps studio promo video
./build/Luster.app/Contents/MacOS/Luster --record-promo build/launch-videos/Luster-promo-silent.mp4
```

### 8.3 Release & Homebrew Checklist
1. Verify **all Swift Testing Release tests pass with zero warnings**:
   ```bash
   swift test -c release
   ```
2. Bump `CFBundleShortVersionString` & `CFBundleVersion` in [Scripts/build_app.sh](Scripts/build_app.sh), update [CHANGELOG.md](CHANGELOG.md), [README.md](README.md), and [docs/index.html](docs/index.html), commit & push `main`.
3. Build Universal (`arm64` + `x86_64`) `.dmg` and checksum:
   ```bash
   ./Scripts/package_dmg.sh --universal
   lipo -info build/Luster.app/Contents/MacOS/Luster
   shasum -a 256 build/Luster-<ver>.dmg
   ```
4. Tag `v<ver>`, push tag, and create GitHub Release on `atelier-astra/luster` with `Luster-<ver>.dmg` + `SHA256SUMS.txt`.
5. Update `Casks/luster.rb` (`version`, `sha256`) in `atelier-astra/homebrew-tap` (using `depends_on macos: :sonoma`, `caveats` with `xattr -cr /Applications/Luster.app`, and **never** deprecated `--no-quarantine` or `postflight`).
6. Verify live download checksum, `brew info --cask atelier-astra/tap/luster`, and `https://atelier-astra.github.io/luster/`.
