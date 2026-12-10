import Foundation

public enum PrescriptionEngine {
    public static func evaluate(
        vitals: SystemVitalsSnapshot,
        battery: BatteryVitals,
        processes: [ProcessRecord],
        cleanupGroups: [CleanupGroup],
        orphans: [OrphanedLeftover],
        launchAgents: [LaunchAgentItem],
        installedApps: [InstalledAppFootprint] = []
    ) -> CheckupReport {
        var score = 100
        var prescriptions: [PrescriptionItem] = []

        // 1. APFS Storage & Swap Synergy Diagnosis (Crucial on 256GB MacBook Air!)
        let strictFreeGB = Double(vitals.storage.strictFreeBytes) / 1_000_000_000.0
        let strictUsedPct = vitals.storage.strictUsedFraction * 100.0
        let swapGB = Double(vitals.memory.swapUsedBytes) / 1_073_741_824.0

        if vitals.storage.totalBytes > 0 && (strictUsedPct >= 88.0 || strictFreeGB < 22.0) {
            let sev: SeverityLevel = (strictUsedPct >= 92.0 || strictFreeGB < 15.0) ? .critical : .warning
            score -= (sev == .critical ? 24 : 14)
            let swapNote = swapGB >= 1.0
                ? " While \(ByteFormatterHelper.formatMemory(vitals.memory.swapUsedBytes)) of SSD swap is active, low SSD headroom accelerates flash wear and slows virtual memory."
                : " Keeping at least 15% free gives APFS snapshots and macOS updates healthy breathing room."
            prescriptions.append(PrescriptionItem(
                id: "rx.storage.headroom",
                title: "SSD Headroom Tight (\(String(format: "%.0f%%", strictUsedPct)) Used)",
                diagnosis: "Only \(ByteFormatterHelper.formatBytes(vitals.storage.strictFreeBytes)) is strictly free on your SSD.\(swapNote)",
                actionLabel: "Open Storage X-Ray",
                targetSection: .storage,
                severity: sev
            ))
        }

        // 2. Unified Memory & Swap Diagnosis
        if vitals.memory.pressureLevel == .critical {
            score -= 25
            prescriptions.append(PrescriptionItem(
                id: "rx.memory.critical",
                title: "Critical Memory Pressure",
                diagnosis: "macOS is heavily compressing memory and writing \(ByteFormatterHelper.formatMemory(vitals.memory.swapUsedBytes)) to SSD swap. Quit large inactive apps to restore snappy responsiveness.",
                actionLabel: "Inspect Processes",
                targetSection: .processes,
                severity: .critical
            ))
        } else if vitals.memory.pressureLevel == .warning || swapGB >= 2.0 {
            score -= 10
            let topMem = processes.first
            let culprit = topMem.map { "\($0.name) (\(ByteFormatterHelper.formatMemory($0.residentBytes)))" } ?? "active browser/dev tabs"
            prescriptions.append(PrescriptionItem(
                id: "rx.memory.swap",
                title: "Elevated SSD Swap (\(ByteFormatterHelper.formatMemory(vitals.memory.swapUsedBytes)))",
                diagnosis: "Unified memory is spilling into SSD swap; largest consumer is \(culprit). Closing unused heavy apps reduces swap writes.",
                actionLabel: "Review Memory Hogs",
                targetSection: .processes,
                severity: .warning
            ))
        }

        // 3. Fanless Thermal Throttling Check
        if vitals.thermalState == .serious || vitals.thermalState == .critical {
            score -= 18
            let topCPU = processes.max(by: { $0.cpuPercent < $1.cpuPercent })
            let culprit = topCPU.map { "\($0.name) at \(String(format: "%.0f%%", $0.cpuPercent)) CPU" } ?? "sustained background compute"
            prescriptions.append(PrescriptionItem(
                id: "rx.thermal.throttle",
                title: "Fanless Thermal Throttling Active",
                diagnosis: "Your MacBook Air is throttling clocks to manage chassis heat. Top contributor: \(culprit).",
                actionLabel: "Triage CPU Load",
                targetSection: .processes,
                severity: .critical
            ))
        } else if vitals.thermalState == .fair {
            score -= 5
            prescriptions.append(PrescriptionItem(
                id: "rx.thermal.warm",
                title: "MacBook Air Running Warm",
                diagnosis: "Thermal state is Fair (still full speed). Watch sustained CPU tasks if running on battery.",
                actionLabel: "View Hardware Vitals",
                targetSection: .hardwareNetwork,
                severity: .advisory
            ))
        }

        // 4. Runaway CPU Process
        if let runaway = processes.first(where: { $0.cpuPercent >= 90.0 && !$0.isProtectedSystemProcess }) {
            score -= 12
            prescriptions.append(PrescriptionItem(
                id: "rx.cpu.runaway.\(runaway.pid)",
                title: "High CPU Consumer: \(runaway.name)",
                diagnosis: "\(runaway.name) is drawing \(String(format: "%.0f%%", runaway.cpuPercent)) CPU and draining battery faster on your fanless Air.",
                actionLabel: "Inspect Process",
                targetSection: .processes,
                severity: .warning
            ))
        }

        // 5. Reclaimable Junk & Developer Caches
        let actionableJunkBytes = cleanupGroups
            .filter(\.isActionableTrash)
            .reduce(UInt64(0)) { $0 &+ $1.totalBytes }
        if actionableJunkBytes >= 500_000_000 {
            score -= (actionableJunkBytes >= 5_000_000_000 ? 10 : 5)
            prescriptions.append(PrescriptionItem(
                id: "rx.junk.reclaimable",
                title: "\(ByteFormatterHelper.formatBytes(actionableJunkBytes)) Safely Reclaimable",
                diagnosis: "Old installers, build caches, and regenerable app caches can be moved safely to Trash without touching personal files.",
                actionLabel: "Review Cleanup Rx",
                targetSection: .cleanup,
                severity: actionableJunkBytes >= 3_000_000_000 ? .warning : .advisory,
                potentialSavingsBytes: actionableJunkBytes
            ))
        }

        // 6. Orphaned Leftovers from Uninstalled Apps
        let orphanBytes = orphans.reduce(UInt64(0)) { $0 &+ $1.sizeBytes }
        if !orphans.isEmpty && orphanBytes >= 100_000_000 {
            score -= 4
            prescriptions.append(PrescriptionItem(
                id: "rx.apps.orphans",
                title: "\(orphans.count) Orphaned App Leftovers (\(ByteFormatterHelper.formatBytes(orphanBytes)))",
                diagnosis: "Previously removed apps left support folders and caches behind in ~/Library.",
                actionLabel: "Inspect Leftovers",
                targetSection: .applications,
                severity: .advisory,
                potentialSavingsBytes: orphanBytes
            ))
        }

        // 7. Intel Rosetta Apps on Apple Silicon
        let rosettaApps = installedApps.filter { $0.architecture == .intelRosetta }
        if !rosettaApps.isEmpty {
            prescriptions.append(PrescriptionItem(
                id: "rx.apps.rosetta",
                title: "\(rosettaApps.count) Intel-Only App\(rosettaApps.count == 1 ? "" : "s") Using Rosetta 2",
                diagnosis: "Updating \(rosettaApps.prefix(2).map(\.name).joined(separator: ", ")) to native Apple Silicon builds cuts RAM and battery draw.",
                actionLabel: "View Apps",
                targetSection: .applications,
                severity: .advisory
            ))
        }

        // 8. Broken / Excessive Startup Agents
        let brokenAgents = launchAgents.filter(\.isBrokenTarget)
        let activeUserAgents = launchAgents.filter { $0.scope == .userAgent && $0.isEnabled && $0.runAtLoad }
        if !brokenAgents.isEmpty {
            score -= 4
            prescriptions.append(PrescriptionItem(
                id: "rx.startup.broken",
                title: "\(brokenAgents.count) Broken Startup Agent\(brokenAgents.count == 1 ? "" : "s")",
                diagnosis: "LaunchAgents still point to missing executables from removed software, causing background retry churn.",
                actionLabel: "Clean Startup Agents",
                targetSection: .startup,
                severity: .warning
            ))
        } else if activeUserAgents.count >= 8 {
            score -= 3
            prescriptions.append(PrescriptionItem(
                id: "rx.startup.many",
                title: "\(activeUserAgents.count) Background Agents Launch at Login",
                diagnosis: "Trimming unused updaters and helpers speeds up wake/login and preserves battery life.",
                actionLabel: "Review Login Agents",
                targetSection: .startup,
                severity: .advisory
            ))
        }

        // 9. Battery Health Advisory
        if battery.isPresent && !battery.isTelemetryRestricted && battery.healthPercent < 82.0 {
            score -= 8
            prescriptions.append(PrescriptionItem(
                id: "rx.battery.health",
                title: "Battery Capacity at \(String(format: "%.0f%%", battery.healthPercent))",
                diagnosis: "After \(battery.cycleCount) charge cycles, battery health is nearing Apple's 80% service threshold.",
                actionLabel: "Check Battery Vitals",
                targetSection: .hardwareNetwork,
                severity: .warning
            ))
        }

        let clampedScore = max(10, min(100, score))
        prescriptions.sort {
            if $0.severity != $1.severity { return $0.severity > $1.severity }
            return ($0.potentialSavingsBytes ?? 0) > ($1.potentialSavingsBytes ?? 0)
        }

        let overallSeverity: SeverityLevel
        if clampedScore >= 85 {
            overallSeverity = .healthy
        } else if clampedScore >= 65 {
            overallSeverity = .warning
        } else {
            overallSeverity = .critical
        }

        let headline: String
        let narrative: String

        if let top = prescriptions.first, top.severity >= .warning {
            headline = top.severity == .critical ? "Action Recommended" : "Tuning Opportunity Found"
            if vitals.storage.strictUsedFraction >= 0.88 && swapGB >= 1.0 {
                narrative = "SSD is \(String(format: "%.0f%%", strictUsedPct)) full (\(ByteFormatterHelper.formatBytes(vitals.storage.strictFreeBytes)) strictly free) while macOS uses \(ByteFormatterHelper.formatMemory(vitals.memory.swapUsedBytes)) of swap. Freeing 10+ GB of caches or old installers will give virtual memory breathing room and reduce SSD wear."
            } else {
                narrative = top.diagnosis
            }
        } else if vitals.memory.totalOccupiedFraction >= 0.72 && vitals.memory.pressureLevel == .normal && swapGB < 0.5 {
            headline = "Healthy & Responsive"
            narrative = "Memory appears \(String(format: "%.0f%%", vitals.memory.totalOccupiedFraction * 100)) occupied, but \(ByteFormatterHelper.formatMemory(vitals.memory.cachedFilesBytes)) is healthy macOS file cache that frees instantly on demand — zero swap pressure, no action needed."
        } else {
            headline = "MacBook Air Running Smoothly"
            narrative = "\(vitals.chipBrand) is \(vitals.thermalState.title.lowercased()) with \(vitals.memory.pressureLevel.label.lowercased()) memory pressure and \(ByteFormatterHelper.formatBytes(vitals.storage.strictFreeBytes)) strictly free on SSD."
        }

        return CheckupReport(
            healthScore: clampedScore,
            headline: headline,
            narrativeRx: narrative,
            severity: overallSeverity,
            prescriptions: prescriptions
        )
    }
}
