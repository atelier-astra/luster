# Luster — by Atelier Astra

*Calm things, carefully made.*

**Luster** is a native macOS system cleaner, visual storage analyzer, exact duplicate finder, developer cache sweeper, app uninstaller, and live Mach/IOKit telemetry monitor — built in pure Swift 6, SwiftUI, AppKit, Darwin `getattrlistbulk(2)` / `libproc`, Quartz Quick Look, CryptoKit, and `AVAudioEngine` under a **Liquid Glass & Swiss Horology** design system. Zero subscriptions, zero background bloat, instant `⌘K` Command Palette, and safety-first Trash-before-delete defaults with instant **Undo**.

| Smart Care | Space Lens Treemap | Live Monitor |
| :---: | :---: | :---: |
| ![Smart Care](docs/screenshots/luster-smartcare.png) | ![Liquid Glass Treemap](docs/screenshots/luster-treemap.png) | ![Live Monitor](docs/screenshots/luster-monitor.png) |

## Download & Install (macOS 14.0+ · Universal Apple Silicon & Intel)

1. Download **`Luster-2.0.0.dmg`** from [GitHub Releases](https://github.com/kevin123george/luster/releases/latest).
2. Open the disk image and drag **Luster.app** into **Applications**.
3. **First launch note (ad-hoc signed):** Luster is distributed ad-hoc signed without paid Apple notarization. If macOS Gatekeeper blocks the first launch, clear the quarantine attribute or right-click → **Open**:
   ```bash
   xattr -cr /Applications/Luster.app
   open /Applications/Luster.app
   ```
4. *(Optional)* Grant **Full Disk Access** in **System Settings → Privacy & Security → Full Disk Access** to scan Safari caches, Mail data, and `~/.Trash`.

## Five Studio Modules

1. **Smart Care (`⌘1`)** — Swiss Horology disk hygiene dial scanning `~/Library/Caches` (with running-app detection, Apple daemon protection & **Never Clean** exclusions), browser caches, logs & crash dumps, QuickLook previews & individual saved window states, opt-in Trash, and opt-in old installers (`>14d`) with instant **Undo (`⌘Z`)** on Trash operations.
2. **Space Lens (`⌘2`)** — Parallel, cancelable APFS-accurate storage analyzer (hardlink-deduplicated & iCloud dataless-aware) featuring **List**, **Squarified Liquid Glass Treemap**, and **Exact SHA-256 Duplicate File Finder** modes, `~/Library` & dotfiles visibility, instant Back/Forward caching (`⌘[` / `⌘]`), native **Quick Look (`Space`)**, keyboard navigation (`↑`/`↓`/`↩`/`⌘⌫`), and a **Large Files (>50 MB)** spotlight.
3. **Developer Junk (`⌘3`)** — Built for real Mac developers: one-click **Official Toolchain Pruners** (`simctl delete unavailable`, `brew cleanup`, `pnpm store prune`, `docker builder prune`), an **Xcode Simulator Runtimes** inspector, `DerivedData` & SwiftUI Previews, DeviceSupport & Archives, CoreSimulator, SwiftPM & Clang, Homebrew, `npm`/`pnpm`/`Yarn`/`Bun`/`CocoaPods`, `pip`/`uv`/`Gradle`/`Cargo`/`Go`, AI & container caches (Ollama, HuggingFace, Docker, OrbStack, Android AVDs), and configurable project build folders with **Select Idle >30d** age filtering.
4. **Apps, Leftovers & Launch Agents (`⌘4`)** — Deduplicated `.app` uninstaller with drag-and-drop onto Window or Dock, `⌘F` search & keyboard nav, Bundle-vs-Data split bar, **Reset Data**, running-app quit controls, `~/Library/Containers`, Group Containers, HTTPStorages, WebKit, Caches, Preferences & per-artifact checkboxes; **Orphaned Leftovers** scanner; and a `~/Library/LaunchAgents` controller with `launchctl` enable/disable switches and safe `bootout` removal.
5. **Live Monitor & Maintenance (`⌘5`)** — Real-time Darwin/Mach CPU sparkline, Activity Monitor–aligned Memory Pressure (`Normal` / `Elevated` / `Critical`) with binary GiB breakdown, live **Network & Disk I/O** sparklines, APFS storage & thermal/battery telemetry, CPU/Memory sortable top processes with real app icons, an **APFS Local Snapshots Timeline** sheet with safe thinning, and a **Customizable Menu Bar Companion** (Free Disk, CPU, Memory, Disk + CPU, Network, or Icon Only) with Launch at Login and quiet low-disk/heavy-Trash alerts.

## Native Darwin Performance Engine

- **Multi-Core `getattrlistbulk(2)` APFS Walker** — Reads batched catalog attributes (`ATTR_FILE_ALLOCSIZE`, `ATTR_FILE_LINKCOUNT`, `ATTR_CMN_FLAGS`, `ATTR_CMN_FILEID`, `ATTR_DIR_MOUNTSTATUS`) via relative `openat(2)` and a flat `[CChar]` arena with non-blocking bounded work-stealing (`<= 6` APFS walkers) — **~3.1× faster** than single-threaded `fts_open` (`316 ms` vs `990 ms` across 111K files) with bit-for-bit hardlink and iCloud `SF_DATALESS` parity, plus automatic `fts_open` fallback on non-APFS volumes.
- **In-Process `libproc` Process Telemetry** — Uses `proc_listpids` + `proc_pidinfo(PROC_PIDTASKINFO)` directly in-process (**~1.3 ms** per sample vs `92 ms` for `/bin/ps`, zero subprocess forks).
- **Progressive `AsyncStream` UI & Parallel CryptoKit SHA-256** — Space Lens folders/treemap tiles and Smart Care categories stream live into the UI as each finishes, while Duplicate Finder hashes candidates across up to 6 concurrent CryptoKit workers.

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
