# Luster — by Atelier Astra

*Calm things, carefully made.*

**Luster** is a native macOS system cleaner, storage analyzer, developer cache sweeper, app uninstaller, and live Mach telemetry monitor — built in pure Swift 6, SwiftUI, AppKit, and `AVAudioEngine` under a **Liquid Glass & Swiss Horology** design system. Zero subscriptions, zero background bloat, and safety-first Trash-before-delete defaults.

## Five Studio Modules

1. **Smart Care (`⌘1`)** — Swiss Horology disk health dial scanning real `~/Library/Caches`, browser caches, logs & crash dumps, QuickLook previews, Trash, and opt-in old installers (`>14d`) with per-item checkboxes and Reveal-in-Finder.
2. **Space Lens (`⌘2`)** — Proportional storage map with interactive folder drill-down, custom folder picker, and a **Large Files (>50 MB)** spotlight with one-click Trash & Reveal.
3. **Developer Junk (`⌘3`)** — Built for real Mac developers: inspects Xcode `DerivedData`, DeviceSupport & Archives, CoreSimulator caches, SwiftPM & Clang module caches, Homebrew bottles, `npm`/`pnpm`/`Yarn`/`Bun`, `pip`/`uv`/`Gradle`/`Cargo`/`Go`, and local project build folders.
4. **Apps & Launch Agents (`⌘4`)** — Indexes installed `.app` bundles with their associated `~/Library` caches, preferences, Application Support, and saved states for clean uninstalls to Trash, plus a `~/Library/LaunchAgents` startup inspector.
5. **Live Monitor & Maintenance (`⌘5`)** — Real-time Darwin/Mach CPU load sparkline, Memory Pressure breakdown (Active, Wired, Compressed, Available), APFS storage bar, thermal/battery/uptime telemetry, live top processes, and one-click DNS & QuickLook cache maintenance — plus a native **Menu Bar Health Companion**.

## Build & Install

```bash
chmod +x Scripts/build_app.sh
./Scripts/build_app.sh install
open "/Applications/Luster.app"
```
