# Changelog

All notable changes to **Luster** by Atelier Astra are documented in this file.

## [3.1.3] — 2026-12-19

### Smart Care Auto-Refresh & Scan Freshness
- **Stale-on-Focus Auto-Refresh (`On Open (>15m)` Default)**: Quietly rescans Smart Care whenever you reopen or bring Luster to the foreground if the last scan is older than 15 minutes — keeping cache numbers fresh with **0% background disk I/O** while closed.
- **Configurable Refresh Cadence in Preferences (`⌘,`)**: Choose between **`On Open (>15m)`**, **`Every 30 min`**, **`Every 1 hour`**, or **`Manual Only`** (strictly for lightweight Smart Care — never auto-runs Space Lens or Docker/Podman CLIs).
- **Manual Checkbox Protection & Quiet Freshness Label**: Pauses auto-refresh automatically whenever you manually edit checkboxes until you clean, click **Safe**, or press **Rescan (`⌘R`)**, suppresses completion chimes on background refreshes, and displays a quiet **`· Updated just now` / `· Updated 12m ago`** timestamp beside the `SMART CARE` and `DEVELOPER JUNK` eyebrow.
- **27-Test Release Suite**: Expanded Swift Testing coverage to **27/27** Release tests passing with zero warnings.

## [3.1.2] — 2026-12-19

### Exact Space Lens Mapping & Full-SSD (`Macintosh HD`) Mode
- **Zero-Truncation APFS Directory Sizing**: Raised Space Lens walking limits to **5,000,000 entries / 64 levels** (and Large Files to 12 levels / 500k entries) so heavy folders like `~/Library`, `~/projects`, `/Users`, and `/Applications` map completely without premature `≥` cutoffs.
- **Dynamic Multi-Core Helper Recruitment (`DarwinFastWalker`)**: Large directories now recruit free APFS worker slots mid-walk and fan out depth-1 & depth-2 subtrees across cores — cutting full-SSD `Macintosh HD (/)` scan time by **>2.2×** (~10 s for ~269 GB) and `Home (~)` to ~5.5 s (~155 GB), over **4× faster** than macOS `du`.
- **`Home | Macintosh HD` Root Switcher & Context Bar**: Added a one-click `Home` / `Macintosh HD` switcher in Space Lens (and `⌘K` commands), explicit inclusion of macOS `UF_HIDDEN` root directories (`/opt`, `/private`, `/usr`), strict APFS exclusions (`/System/Volumes`, `/Volumes`, `/dev`) so `/System/Volumes/Data` is never double-counted, and an honest mapped-vs-used SSD context hint.
- **Protected Root Safety Guards**: Added `SystemScanner.isProtectedRootPath` across `trashPaths` and Space Lens actions so macOS and user roots (`/`, `/System`, `/Applications`, `/Library`, `/Users`, `/opt`, `/private`, `/usr`, `~`, `~/Library`, `~/Downloads`, `~/Desktop`, `~/Documents`) can never be accidentally trashed.

### Default Compact Rail & Design System
- **Compact `74pt` Collapsed Sidebar Default**: Fresh installs now open in the minimal centered `74pt` icon rail (`⌘\` expands smoothly to `204pt`, user choice persists in `UserDefaults`).
- **Dotfiles Visible by Default in Space Lens**: Fresh installs default Space Lens to showing dotfiles (`.android`, `.ollama`, `.cache`, `.local`, `.gradle`) so hidden storage is never silently omitted.
- **Design Documentation & 26-Test Suite**: Added `DESIGN.md` linked to the shared [atelier-astra/design-system](https://github.com/atelier-astra/design-system) repo and expanded Release tests to **26/26** passing with zero warnings.

## [3.1.1] — 2026-12-18

### Podman & Podman Machine Support
- **Full Podman Inspector & Pruner**: Added native `podman` CLI resolution (including `/opt/podman/bin` from the official macOS installer and Homebrew), live Podman v4/v5 JSON array inspection (`system df`, `ps -a`, `images`, `volume ls`), safe 1-click **Prune Dead Podman** (also in `⌘K`), per-image `podman rmi`, container **Stop / Kill / Remove**, and strictly opt-in volume pruning — working cleanly standalone or alongside Docker.
- **Podman Machine VM Management**: Parses `podman machine list --format json`, measures real physical APFS disk blocks consumed by AppleHV/QEMU VM images, surfaces stopped or running Podman VMs right inside **Podman Inspector** even when the machine is stopped, and provides confirmation-gated **Stop** / **Remove Machine** (`podman machine rm -f`).

### Local Kubernetes Caches, Smart Care Streaming & Promo Film
- **Quiet Local K8s Caches & VM Disks**: Added `~/.minikube/cache`, `~/.minikube/machines`, `~/Library/Caches/helm`, `~/.kube/cache`, `~/.kube/http-cache`, `~/.lima`, and `~/Library/Caches/rancher-desktop` to Developer Junk's **AI Models & Container Caches** (strictly opt-in, zero UI clutter unless present).
- **Smart Care Live Streaming Fix**: Included **Crash & Diagnostic Reports** and **iOS & iPadOS Backups** in progressive `streamSmartCare` output so all 8 Smart Care categories stream live cleanly.
- **Website Walkthrough & 24-Test Suite**: Refreshed the embedded tour video (`docs/media/luster-demo.mp4`) with a live-recorded 1080p `v3.1` promo film (`PromoRecorder`) and expanded Swift Testing coverage to **24/24** Release tests passing with zero warnings.

## [3.1.0] — 2026-12-18

### Live Monitor Active TCP Ports & Process Controls
- **Native `libproc` Active Listening Ports (`⌘5` → `Ports` tab)**: Reads all user-owned listening IPv4/IPv6 TCP sockets directly in-process via Darwin `PROC_PIDLISTFDS` + `PROC_PIDFDSOCKETINFO` (~**2 ms**, zero `/usr/sbin/lsof` fork). Displays aligned `:port` badges, service hints (`Vite`, `Ollama`, `Postgres`, `Redis`, `Web / Next`, etc.), amber `LAN` badges for `0.0.0.0`/`::` bindings, instant filter bar, **Open in Browser**, and **Copy `localhost:<port>`**.
- **User Process Stop (`SIGTERM`) & Guarded Force Kill (`SIGKILL`)**: Gracefully stop or confirmation-gated force-kill both GUI apps (`NSRunningApplication`) and background CLI servers (`node`, `python3`, `ollama`, dev servers) directly from `CPU`, `Memory`, or `Ports` tabs while strictly protecting macOS core daemons (`launchd`, `WindowServer`, `Finder`, `Dock`, `/System/Library/CoreServices/*`, `/usr/libexec/*`), other UIDs, and Luster itself.
- **Command Palette Shortcut (`⌘K`)**: Added **Inspect Active Listening Ports** for one-keystroke jumping directly into the `Ports` tab.

### Smart Care Command Center & New Scanners
- **Live Mac Vitals Index Strip**: Added a joined 4-cell clickable telemetry strip directly below Smart Care's hero ruler (`CPU & Thermal`, `Memory Pressure`, `Active Ports`, and `Trash Bin / APFS Purgeable`).
- **Studio Care Opportunities & Bottom Split**: Added an actionable cross-module ledger (Developer Junk/Docker/LLMs, Space Lens & Exact Duplicates, Apps/Leftovers/Launch Agents, Full Disk Access) plus side-by-side **Recent Cleanups** and **Everyday Quick Tunes** (`Flush DNS`, `Reset QuickLook`, `APFS Snapshots Timeline`) cards.
- **Crash Reports & Opt-In iOS Backups Scanners**: Added file-level **Crash & Diagnostic Reports** (`~/Library/Logs/DiagnosticReports`) and opt-in **iOS & iPadOS Backups** (`~/Library/Application Support/MobileSync/Backup`, reading friendly device names & iOS versions from `Info.plist`) with protected-root safety guards.

### Surface Polish, Tactile Motion & Onboarding
- **Match macOS Default & Adjustable Frosted Translucency**: Defaulted fresh installs to **Match macOS** (`.system`: Archival Paper in Light Mode, Matte Blackboard in Dark Mode) with **100% Frosted** translucency, and added a tactile `StudioDraftingSlider` (`0%` Matte → `100%` Frosted) in Preferences and Welcome Onboarding.
- **Subtle Studio Motion (0% Idle CPU)**: Added 3D Fibonacci particle & geodesic constellation orbital indicators, per-tile Space Lens Mechanic pixel-mosaic dissolve reveals, active hairline border beams, category spring choreography, and rolling serif numerals (toggleable in Preferences `⌘,`).
- **Skippable Fresh-Install Welcome Onboarding**: Upgrade-safe 3-step walkthrough (live surface & translucency picker, optional Full Disk Access setup, safety & shortcuts) with always-visible `Skip` / `Esc` and `Replay…` in Preferences & `⌘K`.
- **Space Lens Treemap Drill-Down Fix**: Replaced `.position(x:y:)` with bounded per-tile hit-testing so clicking any folder tile opens its sub-items cleanly, clicking files opens Quick Look, and clicking `Other (N)` switches straight to List view.

### Website, Screenshots & Verification
- **Minimalist Light GitHub Pages Site (`docs/`)**: Redesigned the project website in an airy Archival Paper aesthetic with an interactive 5-module showcase, 13 freshly exported Retina screenshots across Paper & Blackboard, walkthrough video, and one-click Homebrew & DMG install links.
- **23-Test Swift Testing Suite**: Added live in-process Darwin TCP socket detection, protected process guard, translucency clamping, Crash Reports, and iOS Backup `Info.plist` unit tests (23/23 Release tests passing, zero warnings).

## [3.0.0] — 2026-12-18

### Complete Visual Redesign — Paper & Blackboard Studio
- **Unified Dual-Surface Design System (`StudioPalette`)**: Replaced v2's dark-teal glassmorphism with two tactile physical surfaces — **Matte Blackboard (Dark, default)** and **Archival Drafting Paper (Light)** — plus optional **Match macOS** and **Translucent Window Surface** (`NSVisualEffectView` behind-window blur, enabled by default). Switch instantly via the sidebar button, **`⌥⌘T`**, or **`⌘K`**.
- **Minimal M2 Brand Identity**: Redesigned the macOS Dock App Icon (`Scripts/generate_icon.swift`), sidebar `StudioLusterMark`, and custom Retina macOS Menu Bar template icon around one unified minimal emblem — an open warm-chalk storage ring paired with a warm ochre four-point Luster gleam.
- **Collapsible Sidebar Rail (`⌘\`)**: Replaced the crowded 6-orb top bar with a calm, unified 204pt left rail that animates smoothly into a centered 74pt icon rail cleanly aligned beneath macOS traffic lights.
- **Treemap-First Space Lens & Editorial Ledgers**: Set the architectural paper-cut / chalk-block **Squarified Treemap** as Space Lens's default view, replaced the oversized 304pt dial with a full-width serif hero + `DraftingRulerMeter`, removed boxed legacy macOS scrollbar gutters across all scrollable panels, and disabled unwanted system focus rings on keyboard-navigable views.

### Docker & Local LLM Storage Inspectors
- **Full Docker Inspector & Pruner**: Added live `docker system df` inspection across Docker Desktop, OrbStack, and Colima; safe 1-click **Prune Dead Docker** (stopped containers, dangling/unused images, build cache); per-image inspection & removal; container Stop/Kill/Remove controls; and strictly opt-in Volumes management.
- **Local LLM Models & Dead Weights Inspector (`LocalLLMService`)**: Inspects Ollama manifests & blob dependency graphs to safely detect and prune orphaned blobs & partial downloads without touching shared layers, detects interrupted HuggingFace / MLX `.incomplete` files & cached model repos, and surfaces LM Studio, Jan, and GPT4All GGUF weights.

### Distribution & Testing
- **Homebrew Cask Onboarding**: Distributed via `brew install --cask atelier-astra/tap/luster` alongside Universal (`arm64` + `x86_64`) `.dmg` releases and `SHA256SUMS.txt`.
- **Expanded 20-Test Swift Testing Suite**: Added unit tests for Docker NDJSON parsing, Ollama OCI orphan-blob graph preservation, HuggingFace `.incomplete` detection, and v3 `surfaceMode` backwards-compatible preference persistence (20/20 Release tests passing, zero warnings).

## [2.0.0] — 2026-12-17

### Native Darwin Performance Engine
- **Multi-Core `getattrlistbulk(2)` APFS Walker (`DarwinFastWalker`)**: Replaced single-threaded `fts_open` with batched `getattrlistbulk(2)` catalog reads (`ATTR_FILE_ALLOCSIZE`, `ATTR_FILE_LINKCOUNT`, `ATTR_CMN_FLAGS`, `ATTR_CMN_FILEID`, `ATTR_DIR_MOUNTSTATUS`), relative `openat(2)` traversal, a reusable flat `[CChar]` arena, and non-blocking bounded work-stealing (`<= 6` APFS walkers). Measured **3.13× faster** than `fts_open` on Apple M4 APFS (`316.2 ms` vs `990.5 ms` across 111,731 files / 15.51 GB) with bit-for-bit byte parity, cross-thread hardlink deduplication, iCloud `SF_DATALESS` filtering, and automatic `fts_open` fallback on non-APFS volumes.
- **In-Process Darwin `libproc` Process Telemetry**: Replaced `/bin/ps` subprocess spawning with native `proc_listpids` + `proc_pidinfo(PROC_PIDTASKINFO)` (~**1.32 ms** per sample vs `92.20 ms` for `/bin/ps`, zero subprocess forks).
- **Progressive `AsyncStream` UI Streaming**: Space Lens folders, treemap tiles, large files, and Smart Care categories stream live into the UI as each completes.
- **Parallel Bounded CryptoKit SHA-256 Hashing**: Duplicate Finder hashes partial head+tail fingerprints and full SHA-256 digests across up to 6 concurrent workers.
- **Parallel Large-File Finder**: Home directory `>= 50 MB` discovery runs in ~`154.6 ms` with 100% APFS accuracy (no Spotlight indexing blind spots).

### New Studio Capabilities
- **True Undo on Trash (`⌘Z`)**: Moving caches, junk, or duplicates to Trash captures exact restoration paths for one-click restore from the status toast or Edit menu.
- **Never Clean Exclusions**: Right-click or click the eye-slash icon on any cache, folder, or leftover to exclude it permanently across Smart Care, Dev Junk, and Leftovers; manage rules in Studio Preferences.
- **Squarified Liquid Glass Treemap**: Interactive proportional disk visualization in Space Lens with hover inspector bar, click-to-drill-down, and context actions.
- **Exact SHA-256 Duplicate File Finder**: Three-stage exact duplicate scanner (size bucket → 4 KB head+tail fingerprint → full CryptoKit SHA-256) with Keep Oldest / Keep Newest presets and hardlink safety.
- **Native Quick Look (`Space`) & Drag-and-Drop**: Preview any file or folder in place with `QLPreviewPanel`, and drop `.app` bundles or folders directly onto the Luster window or Dock icon.
- **Official Developer Toolchain Pruners & Simulator Runtimes**: One-click `simctl delete unavailable`, `brew cleanup`, `pnpm store prune`, `docker builder prune`, plus an interactive Xcode Simulator Runtimes inspector and **Select Idle >30d** filter for project build artifacts.
- **Live Network & Disk I/O Sparklines + APFS Local Snapshots Timeline**: Real-time `getifaddrs` network throughput and IOKit block storage I/O rates alongside an APFS Time Machine local snapshot inspector with safe thinning.
- **Customizable Menu Bar Companion & Quiet Health Alerts**: Choose Free Disk, CPU, Memory, Disk + CPU, Network, or Icon Only readouts, Launch at Login (`SMAppService`), quick module jumps, and once-per-day low-disk / heavy-Trash macOS notifications.
- **`⌘K` Liquid Glass Command Palette**: Instant keyboard access to all 5 modules, scans, pruners, maintenance tasks, themes, and preferences.

### Safety, Architecture & UI/UX Polish
- **Modular Swift 6 `LusterCore` Package + 18-Test Swift Testing Suite**: Split state into dedicated stores (`CleanupStore`, `SpaceLensStore`, `AppsStore`, `TelemetryStore`, `PreferencesStore`) with strict Swift 6 concurrency and zero warnings.
- **Safety Hardening**: Fixed Mach `host_port` leaks, aligned Memory Pressure & binary GiB math with macOS Activity Monitor, protected running-app caches & Apple system daemons, refused unsafe root deletions, and separated Trashed vs Permanently Freed lifetime totals.
- **Liquid Glass & Swiss Horology Polish**: Replaced the boxed `Aa` badge with a settled open-vector horological `LusterMark`, moved Full Disk Access status into a compact shield popover, added semantic status colors (`LusterSemantic`), tactile button micro-interactions, sliding `matchedGeometryEffect` tab pills, clickable Space Lens breadcrumbs, App Bundle-vs-Data split bar + Reset Data action, and real process app icons.
- **Universal Release Packaging**: Added `Scripts/package_dmg.sh` supporting Universal (`arm64` + `x86_64`) builds, compressed UDZO `.dmg` packaging, and optional Developer ID signing & notarization.

## [1.0.0] — 2026-12-11
- Initial release of Luster with Smart Care, Space Lens, Developer Junk, App Uninstaller, Live Monitor, Menu Bar companion, 5 Atelier Astra themes, and synthesized `AVAudioEngine` chimes.
