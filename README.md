# Luster — by Atelier Astra

*Calm things, carefully made.*

**Luster** is a native macOS system cleaner, visual storage treemap, exact duplicate finder, Docker & local LLM pruner, app uninstaller, and live Mach/IOKit telemetry & active TCP port monitor — built in pure Swift 6, SwiftUI, AppKit, Darwin `getattrlistbulk(2)` / `libproc`, Quartz Quick Look, CryptoKit, and `AVAudioEngine` under an adaptive **Archival Drafting Paper & Matte Blackboard** design system. Zero subscriptions, zero background bloat, instant `⌘K` Command Palette, and Trash-first safety defaults with **`⌘Z` Undo**.

🌐 **Website:** [atelier-astra.github.io/luster](https://atelier-astra.github.io/luster/)

| Smart Care (Archival Paper) | Space Lens Treemap | Live Monitor & Active Ports |
| :---: | :---: | :---: |
| ![Smart Care — Archival Paper](docs/screenshots/luster-paper-smartcare.png) | ![Space Lens Treemap](docs/screenshots/luster-paper-treemap.png) | ![Live Monitor & Active Ports](docs/screenshots/luster-paper-ports.png) |

| Matte Blackboard (`⌥⌘T`) | Developer Junk (Docker & LLMs) | Applications & Leftovers |
| :---: | :---: | :---: |
| ![Smart Care — Matte Blackboard](docs/screenshots/luster-smartcare.png) | ![Developer Junk](docs/screenshots/luster-devjunk.png) | ![Applications](docs/screenshots/luster-apps.png) |

## Install via Homebrew (Recommended · macOS 14.0+ Universal)

```bash
brew tap atelier-astra/tap
brew trust atelier-astra/tap
brew install --cask atelier-astra/tap/luster
```

*(Ad-hoc signed: if macOS Gatekeeper prompts on first launch, clear quarantine once with `xattr -cr /Applications/Luster.app`.)*

Upgrade anytime with `brew upgrade --cask luster`.

### Manual Download (DMG)

1. Download **`Luster-3.1.3.dmg`** from [GitHub Releases](https://github.com/atelier-astra/luster/releases/latest).
2. Open the disk image and drag **Luster.app** into **Applications**.
3. **First launch note (ad-hoc signed):** Luster is distributed ad-hoc signed without paid Apple notarization. If macOS Gatekeeper blocks the first launch (manual DMG installs), clear the quarantine attribute or right-click → **Open**:
   ```bash
   xattr -cr /Applications/Luster.app
   open /Applications/Luster.app
   ```
4. *(Optional)* Grant **Full Disk Access** in **System Settings → Privacy & Security → Full Disk Access** to scan Safari caches, Mail data, local iOS backups, and `~/.Trash`.

## Five Studio Modules

1. **Smart Care (`⌘1`)** — Editorial serif hero, precision drafting-tick ruler, live **Mac Vitals Index Strip** (`CPU & Thermal`, `Memory Pressure`, `Active Ports`, `Trash / APFS Purgeable`), **Studio Care Opportunities**, **Recent Cleanups**, and **Everyday Quick Tunes** alongside flat hairline-ruled ledgers scanning `~/Library/Caches` (with running-app detection, Apple daemon protection & **Never Clean** exclusions), browser caches, app logs, individual **Crash & Diagnostic Reports**, QuickLook previews, opt-in Trash, opt-in old installers (`>14d`), and opt-in **iOS & iPadOS Backups** with instant **Undo (`⌘Z`)**.
2. **Space Lens (`⌘2`)** — Multi-core APFS-accurate storage analyzer (hardlink-deduplicated & iCloud dataless-aware) with one-click **`Home | Macintosh HD`** switching, exact deep-tree mapping without premature truncation, click-to-drill architectural **Squarified Treemap** with Mechanic pixel-mosaic tile reveal, **List** and **Exact SHA-256 Duplicate File Finder** modes, dotfiles toggle, protected root guards, instant Back/Forward caching (`⌘[` / `⌘]`), native **Quick Look (`Space`)**, keyboard navigation (`↑`/`↓`/`↩`/`⌘⌫`), and a **Large Files (>50 MB)** ledger.
3. **Developer Junk (`⌘3`)** — Built for real Mac engineers & local-AI workflows:
   - **Docker & Podman Inspectors & Pruners**: Live `system df` inspection across Docker Desktop, OrbStack, Colima, Rancher Desktop, and **Podman / Podman Desktop** (including stopped/running **Podman Machine** AppleHV/QEMU VMs with real APFS block sizing and safe `podman machine rm -f`), safe 1-click **Prune Dead Docker / Podman**, per-image removal, container Stop/Kill/Remove controls, and strictly opt-in Volumes.
   - **Local LLM Models & Dead Weights Inspector**: Native Ollama OCI manifest dependency graph detecting orphaned blobs & partial pulls (preserving shared layers), HuggingFace / MLX `.incomplete` files & model repos, plus LM Studio, Jan, and GPT4All GGUF weights.
   - **Toolchains, Local K8s & Build Caches**: One-click `simctl delete unavailable`, `brew cleanup`, `pnpm store prune`, Xcode Simulator Runtimes inspector, local Kubernetes caches (`Minikube`, `Helm`, `kubectl`, `Lima`), `DerivedData`, DeviceSupport, SwiftPM, Cargo, Gradle, Go, `node_modules` & project build folders with **Select Idle >30d** age filtering.
4. **Apps, Leftovers & Launch Agents (`⌘4`)** — Deduplicated `.app` uninstaller with drag-and-drop onto Window or Dock, `⌘F` search & keyboard nav, Bundle-vs-Data split drafting ruler, **Reset Data**, running-app quit controls, per-artifact checkboxes across Containers/Caches/Preferences; **Orphaned Leftovers** scanner; and a `~/Library/LaunchAgents` controller with `launchctl` enable/disable switches and safe `bootout` removal.
5. **Live Monitor, Active Ports & Maintenance (`⌘5`)** — Hairline-divided Darwin/Mach CPU oscilloscope, Activity Monitor–aligned Memory Pressure (`Normal` / `Elevated` / `Critical`) with binary GiB breakdown, live **Network & Disk I/O** sparklines, APFS storage & thermal/battery specs, **CPU / Memory / Active Listening Ports** ledger (`libproc` TCP socket discovery in ~2 ms with service hints, `LAN` exposure badges, Open in Browser, Copy `localhost:<port>`, and guarded `SIGTERM` / `SIGKILL` controls for any user process), **APFS Local Snapshots Timeline** sheet with safe thinning, and a customizable **Menu Bar Companion** (`Luster` open-ring template icon + Free Disk, CPU, Memory, Disk + CPU, Network, or Icon Only) with Launch at Login and quiet alerts.

## Tactile Studio Chrome & Shortcuts

- **`⌥⌘T`** — Instant switch between **Archival Drafting Paper (Light)** and **Matte Blackboard (Dark)** — defaults to **Match macOS** with adjustable **0%–100% Frosted Translucency** (default 100% frosted) in Preferences (`⌘,`).
- **`⌘\`** — Collapse or expand the left sidebar between the 204pt full rail and a compact 74pt icon rail.
- **`⌘K`** — Command Palette for every module, Active Ports, scans, Docker/LLM pruners, surface & motion toggles, onboarding replay, and maintenance tasks.
- **`⌘Z`** — Restore the most recently trashed batch back to its exact original paths.

## Native Darwin Performance Engine

- **Multi-Core `getattrlistbulk(2)` APFS Walker** — Reads batched catalog attributes (`ATTR_FILE_ALLOCSIZE`, `ATTR_FILE_LINKCOUNT`, `ATTR_CMN_FLAGS`, `ATTR_CMN_FILEID`, `ATTR_DIR_MOUNTSTATUS`) via relative `openat(2)` and a flat `[CChar]` arena with non-blocking bounded work-stealing (`<= 6` APFS walkers) — **~3× faster** than single-threaded `fts_open` with bit-for-bit hardlink and iCloud `SF_DATALESS` parity, plus automatic `fts_open` fallback on non-APFS volumes.
- **In-Process `libproc` Process & Port Telemetry** — Uses `proc_listpids`, `proc_pidinfo(PROC_PIDTASKINFO)`, and `PROC_PIDLISTFDS` / `PROC_PIDFDSOCKETINFO` directly in-process (**~2 ms** per sample for both top processes and all active TCP listeners, zero `/bin/ps` or `/usr/sbin/lsof` forks).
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

## Website preview

The GitHub Pages landing page lives in [`docs/`](docs/index.html). To preview it locally, run
`python3 -m http.server 8000 --directory docs` and open `http://localhost:8000`.
To publish it with GitHub Pages, configure the repository's Pages source to use the
`/docs` folder on the desired branch. The embedded demo contains real Luster screen
recordings; its music is [Minimal Techno Electronic Background](https://pixabay.com/music/ambient-minimal-techno-electronic-background-drumless-ambient-loop-560595/) by Musinova, used under the Pixabay Content License.
