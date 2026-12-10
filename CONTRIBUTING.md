# Contributing to Mac Medic

Contributions, bug reports, and Pull Requests are very welcome!

## Prerequisites
- **macOS 14 (Sonoma) or newer** on Apple Silicon (`arm64`) or Intel
- **Xcode Command Line Tools** (Swift 5.10+) — zero external Swift packages or Node/Electron dependencies required

## Getting Started
1. Fork this repository and create a feature branch from `main`:
   ```bash
   git checkout -b feat/your-improvement
   ```
2. Build and package `Mac Medic.app`:
   ```bash
   ./scripts/build_app.sh
   open "Mac Medic.app"
   ```
3. Run the automated verification suite before opening a PR:
   ```bash
   swift run MacMedicVerify
   ```
   *(All 10 suites must pass with exit code `0`.)*

## Safety & Architecture Guardrails (Required for All PRs)
Mac Medic runs directly on users' personal Macs, so every PR must preserve these invariants:
- **Reversible Trash Only**: Never call `FileManager.removeItem` or shell `rm` on user files. Route all deletions through `SafeRemediationService.moveItemsToTrash(...)` (`FileManager.trashItem`) behind a confirmation sheet.
- **Protected System & Self-Uninstall Guardrails**: Keep `/`, `/System/*`, `/Applications` root, `/Applications/Utilities/*`, `~/Library/{Mail,Messages,Safari,Keychains}`, `~/.ssh`, `com.apple.*` library items, and `Mac Medic.app` strictly blocked in `SafeRemediationService.isSafeToTrash`.
- **Zero Main-Thread Blocking**: Keep Darwin `<libproc.h>`, IOKit, filesystem scans, and Trash operations off `@MainActor`.
- **Light Mode, Dark Mode & Compact Window Polish**: Test UI changes in both Dark and Light appearance as well as minimum window size (`1020×680`). You can generate automated QA screenshots with:
  ```bash
  "Mac Medic.app/Contents/MacOS/MacMedicApp" --qa-snapshots /tmp/macmedic-qa
  ```

## Submitting a Pull Request
1. Keep PRs focused and well-scoped.
2. Fill out the PR template checklist (attach before/after screenshots for UI changes).
3. Ensure GitHub Actions CI (`build-and-verify`) passes cleanly.
