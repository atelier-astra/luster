# Luster — by Atelier Astra

*Calm things, carefully made.*

**Luster** is a native macOS system cleaner, visual storage treemap, exact duplicate finder, Docker & local LLM pruner, app uninstaller, and live Mach/IOKit telemetry monitor — built in pure Swift 6, SwiftUI, AppKit, Darwin `getattrlistbulk(2)` / `libproc`, Quartz Quick Look, CryptoKit, and `AVAudioEngine` under a unified **Matte Blackboard & Archival Drafting Paper** design system. Zero subscriptions, zero background bloat, instant `⌘K` Command Palette, and Trash-first safety defaults with **`⌘Z` Undo**.

| Matte Blackboard (Smart Care) | Space Lens Treemap | Archival Drafting Paper (`⌥⌘T`) |
| :---: | :---: | :---: |
| ![Smart Care — Matte Blackboard](docs/screenshots/luster-smartcare.png) | ![Space Lens Treemap](docs/screenshots/luster-treemap.png) | ![Space Lens — Archival Paper](docs/screenshots/luster-paper-treemap.png) |

| Developer Junk (Docker & LLMs) | Applications & Leftovers | Live Monitor |
| :---: | :---: | :---: |
| ![Developer Junk](docs/screenshots/luster-devjunk.png) | ![Applications](docs/screenshots/luster-apps.png) | ![Live Monitor](docs/screenshots/luster-monitor.png) |

## Install via Homebrew (Recommended · macOS 14.0+ Universal)

```bash
brew install --cask kevin123george/tap/luster
```

Or tap first and install:

```bash
brew tap kevin123george/tap
brew install --cask luster
```

### Manual Download (DMG)

1. Download **`Luster-3.0.0.dmg`** from [GitHub Releases](https://github.com/kevin123george/luster/releases/latest).
2. Open the disk image and drag **Luster.app** into **Applications**.
3. **First launch note (ad-hoc signed):** Luster is distributed ad-hoc signed without paid Apple notarization. If macOS Gatekeeper blocks the first launch (manual DMG installs), clear the quarantine attribute or right-click → **Open**:
   ```bash
   xattr -cr /Applications/Luster.app
   open /Applications/Luster.app
   ```
4. *(Optional)* Grant **Full Disk Access** in **System Settings → Privacy & Security → Full Disk Access** to scan Safari caches, Mail data, and `~/.Trash`.

## Five Studio Modules

1. **Smart Care (`⌘1`)** — Editorial serif hero, precision drafting-tick ruler, and flat hairline-ruled ledgers scanning `~/Library/Caches` (with running-app detection, Apple daemon protection & **Never Clean** exclusions), browser caches, logs & crash dumps, QuickLook previews, opt-in Trash, and opt-in old installers (`>14d`) with instant **Undo (`⌘Z`)**.
2. **Space Lens (`⌘2`)** — Parallel, cancelable APFS-accurate storage analyzer (hardlink-deduplicated & iCloud dataless-aware) opening directly into an architectural paper-cut / chalk-block **Squarified Treemap**, with **List** and **Exact SHA-256 Duplicate File Finder** modes, `~/Library` & dotfiles toggle, instant Back/Forward caching (`⌘[` / `⌘]`), native **Quick Look (`Space`)**, keyboard navigation (`↑`/`↓`/`↩`/`⌘⌫`), and a **Large Files (>50 MB)** ledger.
3. **Developer Junk (`⌘3`)** — Built for real Mac engineers & local-AI workflows:
   - **Docker Inspector & Pruner**: Live `docker system df` summary (Docker Desktop, OrbStack, Colima), safe 1-click **Prune Dead Docker** (stopped containers, dangling/unused images & build cache), per-image inspector, container Stop/Kill/Remove controls, and strictly opt-in Volumes.
   - **Local LLM Models & Dead Weights Inspector**: Native Ollama OCI manifest dependency graph detecting orphaned blobs & partial pulls (preserving shared layers), HuggingFace / MLX `.incomplete` files & model repos, plus LM Studio, Jan, and GPT4All GGUF weights.
   - **Toolchains & Build Caches**: One-click `simctl delete unavailable`, `brew cleanup`, `pnpm store prune`, Xcode Simulator Runtimes inspector, `DerivedData`, DeviceSupport, SwiftPM, Cargo, Gradle, Go, `node_modules` & project build folders with **Select Idle >30d** age filtering.
4. **Apps, Leftovers & Launch Agents (`⌘4`)** — Deduplicated `.app` uninstaller with drag-and-drop onto Window or Dock, `⌘F` search & keyboard nav, Bundle-vs-Data split drafting ruler, **Reset Data**, running-app quit controls, per-artifact checkboxes across Containers/Caches/Preferences; **Orphaned Leftovers** scanner; and a `~/Library/LaunchAgents` controller with `launchctl` enable/disable switches and safe `bootout` removal.
5. **Live Monitor & Maintenance (`⌘5`)** — Hairline-divided Darwin/Mach CPU oscilloscope, Activity Monitor–aligned Memory Pressure (`Normal` / `Elevated` / `Critical`) with binary GiB breakdown, live **Network & Disk I/O** sparklines, APFS storage & thermal/battery specs, CPU/Memory sortable top processes with real app icons, **APFS Local Snapshots Timeline** sheet with safe thinning, and a customizable **Menu Bar Companion** (`Luster` open-ring template icon + Free Disk, CPU, Memory, Disk + CPU, Network, or Icon Only) with Launch at Login and quiet alerts.

## Tactile Studio Chrome & Shortcuts

- **`⌥⌘T`** — Instant switch between **Matte Blackboard (Dark, default)** and **Archival Drafting Paper (Light)** (plus **Match macOS** & **Translucent Window Surface** in Preferences `⌘,`).
- **`⌘\`** — Collapse or expand the left sidebar between the 204pt full rail and a compact 74pt icon rail.
- **`⌘K`** — Command Palette for every module, scan, Docker/LLM pruner, surface toggle, and maintenance task.
- **`⌘Z`** — Restore the most recently trashed batch back to its exact original paths.

## Native Darwin Performance Engine

- **Multi-Core `getattrlistbulk(2)` APFS Walker** — Reads batched catalog attributes (`ATTR_FILE_ALLOCSIZE`, `ATTR_FILE_LINKCOUNT`, `ATTR_CMN_FLAGS`, `ATTR_CMN_FILEID`, `ATTR_DIR_MOUNTSTATUS`) via relative `openat(2)` and a flat `[CChar]` arena with non-blocking bounded work-stealing (`<= 6` APFS walkers) — **~3× faster** than single-threaded `fts_open` with bit-for-bit hardlink and iCloud `SF_DATALESS` parity, plus automatic `fts_open` fallback on non-APFS volumes.
- **In-Process `libproc` Process Telemetry** — Uses `proc_listpids` + `proc_pidinfo(PROC_PIDTASKINFO)` directly in-process (**~1.1 ms** per sample vs `92 ms` for `/bin/ps`, zero subprocess forks).
- **Progressive `AsyncStream` UI & Parallel CryptoKit SHA-256** — Space Lens folders/treemap tiles and Smart Care categories stream live as each completes, while Duplicate Finder hashes candidates across up to 6 concurrent CryptoKit workers.

## Build, Test & Package from Source

Requires macOS 14.0+ and Xcode / Swift 6 toolchain:

```bash
swift test -c release
chmod +x Scripts/build_app.sh Scripts/package_dmg.sh
./Scripts/build_app.sh install
open /Applications/Luster.app
```

Create a distributable Universal (`arm64` + `x86_64`) `.dmg` (optionally signed and notarized):

```bash
./Scripts/package_dmg.sh --universal
# Or signed + notarized:
CODESIGN_IDENTITY="Developer ID Application: Your Name" NOTARY_PROFILE="AC_PASSWORD" ./Scripts/package_dmg.sh --universal
```
