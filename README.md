<p align="center">
  <img src="docs/screenshots/app-icon.png" alt="Mac Medic App Icon" width="120" />
</p>

<h1 align="center">Mac Medic</h1>

<p align="center">
  <strong>A lightweight, zero-dependency native macOS (Swift + SwiftUI) personal computer doctor engineered for Apple Silicon Macs.</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14%2B%20Apple%20Silicon-000000?logo=apple&logoColor=white" alt="macOS 14+ Apple Silicon" />
  <img src="https://img.shields.io/badge/Swift-5.10%2B%20%2F%20SwiftUI-F05138?logo=swift&logoColor=white" alt="Swift 5.10+ / SwiftUI" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-2AC79E" alt="MIT License" /></a>
  <a href="CONTRIBUTING.md"><img src="https://img.shields.io/badge/PRs-Welcome-E6394B" alt="PRs Welcome" /></a>
</p>

---

**Mac Medic** pairs a tactile, studio-crafted macOS diagnostic workbench with a live **Menu Bar Pulse** mini-monitor — using ~27 MB of RAM and **zero external dependencies or Electron bloat**. It helps you understand real APFS storage usage visually, completely uninstall apps and their hidden `~/Library` leftovers, relieve unified memory swap pressure, clean safe caches, audit startup agents, and track MacBook Air battery and fanless thermal health.

<p align="center">
  <img src="docs/screenshots/smart-checkup.png" alt="Mac Medic Smart Checkup" width="100%" />
</p>

## Highlights & Diagnostic Bays

| Shortcut | Bay | What It Does |
| :--- | :--- | :--- |
| **`⌘1`** | **Smart Checkup** | Live `0–100` Health Score with sculpted Medical Cross emblem, plain-English Doctor's Rx (translating Unified Memory file cache vs. SSD swap pressure and APFS free/purgeable space), 1-click **Smart Care Fix**, and 4 interactive health cards. |
| **`⌘2`** | **Storage X-Ray** | Cancellable background scanner (physical allocated SSD bytes + symlink-loop safe) with **4 visual modes** — **Squarified Treemap**, **3-Ring Radial Sunburst**, **Category & Extension Spectrum**, and **Large & Stale Files** (`>90d` untouched) — plus a DaisyDisk-style **Cleanup Basket** to collect items across folders and trash them together. |
| **`⌘3`** | **App Uninstaller** | Master-detail **Complete App Uninstaller & Resetter** scanning `.app` bundles, `Application Support`, `Containers`, `Group Containers`, `Caches`, `Logs`, `HTTPStorages`, `WebKit`, `Preferences`, `Saved Application State`, and `LaunchAgents`. Includes **Uninstall App**, **Batch Uninstall**, **Reset App to Fresh State**, **Clear Cache Only**, **Intel / Rosetta** detection, and **Deleted App Leftovers** cleanup. |
| **`⌘4`** | **Quick Clean** | Transparent, checkbox-controlled cleanup for old `.dmg`/`.pkg`/`.xip` installers in Downloads, developer caches (Xcode, Homebrew, npm, pnpm, yarn, pip, Cargo, Gradle), third-party app caches, and logs — plus 1-click **Reset QuickLook Thumbnails**, **Flush DNS Cache**, and **Open Trash**. |
| **`⌘5`** | **Speed & Memory** | Native Darwin `<libproc.h>` process monitor (zero `/bin/ps` polling overhead), Unified Memory & Swap Relief studio bar, friendly default **Open Apps** view with 1-click **Quit Selected Apps**, optional **Show All Background Processes**, and a built-in switcher to **Login & Startup Items**. |
| **`⌘6`** | **Startup Items** | Plain-English audit of `LaunchAgents` and `LaunchDaemons`, custom toggles to safely disable/re-enable user login agents, and 1-click removal for broken leftovers pointing to uninstalled apps. |
| **`⌘7`** | **Battery & Network** | Apple Silicon IOKit battery cell visual (charge %, max health mAh vs. factory design, cycle lifespan `/ 1,000`, live wattage `W`, temp `°C`), 3-stage **Fanless Silicon Thermal Meter**, live `en*` download/upload sparklines, DNS/HTTPS latency check, and labeled **Active Local Dev Servers** (`:3000`, `:5173`, `:5432`, `:11434`, etc.). |
| **Menu Bar** | **Menu Bar Pulse** | Glanceable stethoscope/medical-case status bar popover with live CPU, Memory & Swap, SSD Free, Battery, and top memory app quick-quit. |

### Screenshots

<table>
  <tr>
    <td><img src="docs/screenshots/app-uninstaller.png" alt="App Uninstaller Workbench" /></td>
    <td><img src="docs/screenshots/storage-xray.png" alt="Storage X-Ray Treemap & Cleanup Basket" /></td>
  </tr>
  <tr>
    <td align="center"><em>Complete App Uninstaller &amp; Itemized Library Breakdown</em></td>
    <td align="center"><em>Storage X-Ray Treemap &amp; Multi-Folder Cleanup Basket</em></td>
  </tr>
  <tr>
    <td><img src="docs/screenshots/battery-network.png" alt="Battery, Fanless Thermals & Network" /></td>
    <td><img src="docs/screenshots/smart-checkup-light.png" alt="Smart Checkup Light Mode" /></td>
  </tr>
  <tr>
    <td align="center"><em>MacBook Air Battery Cell, Fanless Thermals &amp; Local Servers</em></td>
    <td align="center"><em>Porcelain Light Mode Appearance</em></td>
  </tr>
</table>

---

## Safety Guarantees

- **100% Reversible Trash Remediation** — Mac Medic never calls `FileManager.removeItem` or `rm -rf` on user files. Every uninstall, reset, basket cleanup, and junk cleanup shows an itemized confirmation sheet and moves files via `FileManager.trashItem`, so anything can be restored from Finder's Trash.
- **Protected System & Self-Uninstall Guardrails** — `/`, `/System/*`, `/Applications` root, `/Applications/Utilities/*`, `~`, `~/Desktop`, `~/Documents`, `~/Library/{Keychains,Mail,Messages,Safari}`, `~/.ssh`, `com.apple.*` library items, `Mac Medic.app` itself, and critical macOS processes (`launchd`, `WindowServer`, `Finder`, root daemons) are strictly blocked from removal or termination.
- **Non-Blocking Native Architecture** — Pure Darwin/Mach/IOKit telemetry runs off `@MainActor`, keeping 120Hz scrolling smooth and RAM footprint minimal.

---

## Quick Start (Build & Run from Source)

Requires **macOS 14+** and **Xcode Command Line Tools** (Swift 5.10+). No external packages needed.

```bash
git clone https://github.com/opethlike/mac-medic.git
cd mac-medic
chmod +x scripts/build_app.sh scripts/generate_icon.swift
./scripts/build_app.sh
open "Mac Medic.app"
```

### Run Automated Verification Suite
```bash
swift run MacMedicVerify
```
Runs all **10 verification suites** covering Squarified Treemap conservation, Sunburst arc bounds, APFS purgeable clamping, Apple Silicon battery math, PrescriptionEngine diagnoses, LaunchAgent plist parsing, safe-trash & app-uninstaller guardrails, live Darwin telemetry, and end-to-end symlink-loop storage scanning.

---

## Contributing & Pull Requests

Pull Requests are open and welcome! See [CONTRIBUTING.md](CONTRIBUTING.md) for setup, safety guardrails, Light/Dark visual QA snapshots (`--qa-snapshots`), and our PR checklist.

## License

MIT — see [LICENSE](LICENSE).
