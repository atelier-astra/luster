# Changelog

All notable changes to **Luster** by Atelier Astra are documented in this file.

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
- **Homebrew Cask Onboarding**: Distributed via `brew install --cask kevin123george/tap/luster` alongside Universal (`arm64` + `x86_64`) `.dmg` releases and `SHA256SUMS.txt`.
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
