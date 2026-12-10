## Summary
<!-- Briefly describe what this PR changes and why. -->

## Type of Change
- [ ] Bug fix
- [ ] New feature / diagnostic tool
- [ ] UI / visual polish
- [ ] Performance or refactoring
- [ ] Documentation / CI

## Screenshots (if UI changed)
<!-- Attach Dark Mode and/or Light Mode screenshots (e.g. via `--qa-snapshots`). -->

## Verification Checklist
- [ ] `swift run MacMedicVerify` passes all verification suites (`exit 0`)
- [ ] `./scripts/build_app.sh` builds and ad-hoc signs `Mac Medic.app` cleanly with zero Swift errors/warnings
- [ ] All user file removals use reversible `FileManager.trashItem` via `SafeRemediationService` (no `removeItem` / `rm -rf`)
- [ ] Protected system paths & core macOS processes remain strictly blocked
- [ ] Tested in both Dark Mode and Light Mode (including compact `1020×680` window size if UI changed)
