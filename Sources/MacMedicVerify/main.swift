import Foundation
import CoreGraphics
import MacMedicCore

var failures: [String] = []

func expect(_ condition: Bool, _ message: String) {
    if !condition {
        failures.append(message)
        fputs("  [FAIL] \(message)\n", stderr)
    }
}

func runSuite(_ name: String, _ block: () -> Void) {
    let before = failures.count
    block()
    if failures.count == before {
        print("[PASS] \(name)")
    } else {
        print("[FAIL] \(name) (\(failures.count - before) assertion failure(s))")
    }
}

// 1. Squarified Treemap Geometry
runSuite("1. Squarified Treemap geometry & edge cases") {
    let base = URL(fileURLWithPath: "/tmp/test")
    let nodes = [
        StorageNode(url: base.appendingPathComponent("A"), name: "A", sizeBytes: 500, isDirectory: true),
        StorageNode(url: base.appendingPathComponent("B"), name: "B", sizeBytes: 300, isDirectory: true),
        StorageNode(url: base.appendingPathComponent("C"), name: "C", sizeBytes: 120, isDirectory: false),
        StorageNode(url: base.appendingPathComponent("D"), name: "D", sizeBytes: 60, isDirectory: false),
        StorageNode(url: base.appendingPathComponent("E"), name: "E", sizeBytes: 20, isDirectory: false)
    ]
    let bounds = CGRect(x: 0, y: 0, width: 800, height: 500)
    let rects = VisualizationLayoutEngine.squarifiedTreemap(nodes: nodes, in: bounds)
    expect(rects.count == 5, "Expected 5 treemap rects, got \(rects.count)")

    let expectedArea = Double(bounds.width * bounds.height)
    let actualArea = rects.reduce(0.0) { $0 + ($1.width * $1.height) }
    let relErr = abs(actualArea - expectedArea) / expectedArea
    expect(relErr < 0.001, "Area conservation drift too large: \(relErr)")

    // Check zero NaNs and zero overlaps
    for i in 0..<rects.count {
        let r1 = rects[i]
        expect(!r1.x.isNaN && !r1.y.isNaN && !r1.width.isNaN && !r1.height.isNaN, "NaN in rect \(r1.node.name)")
        expect(r1.width > 0 && r1.height > 0, "Non-positive dimensions in \(r1.node.name)")
        for j in (i + 1)..<rects.count {
            let inter = r1.cgRect.insetBy(dx: 0.5, dy: 0.5).intersection(rects[j].cgRect.insetBy(dx: 0.5, dy: 0.5))
            expect(inter.isNull || inter.width <= 0 || inter.height <= 0, "Overlap between \(r1.node.name) and \(rects[j].node.name)")
        }
    }

    // Empty and zero-byte edge cases
    expect(VisualizationLayoutEngine.squarifiedTreemap(nodes: [], in: bounds).isEmpty, "Empty input must yield empty rects")
    let zeroNode = StorageNode(url: base.appendingPathComponent("Z"), name: "Z", sizeBytes: 0, isDirectory: false)
    expect(VisualizationLayoutEngine.squarifiedTreemap(nodes: [zeroNode], in: bounds).isEmpty, "Zero-byte input must yield empty rects")
}

// 2. Radial Sunburst Layout
runSuite("2. Radial Sunburst arc layout & bounds") {
    let base = URL(fileURLWithPath: "/tmp/sun")
    let c1 = StorageNode(url: base.appendingPathComponent("A/a1"), name: "a1", sizeBytes: 400, isDirectory: false)
    let c2 = StorageNode(url: base.appendingPathComponent("A/a2"), name: "a2", sizeBytes: 200, isDirectory: false)
    let dirA = StorageNode(url: base.appendingPathComponent("A"), name: "A", sizeBytes: 600, isDirectory: true, children: [c1, c2])
    let dirB = StorageNode(url: base.appendingPathComponent("B"), name: "B", sizeBytes: 400, isDirectory: true)
    let root = StorageNode(url: base, name: "Root", sizeBytes: 1000, isDirectory: true, children: [dirA, dirB])

    let arcs = VisualizationLayoutEngine.sunburstArcs(root: root, maxDepth: 3)
    let depth1 = arcs.filter { $0.depth == 1 }
    let depth2 = arcs.filter { $0.depth == 2 }
    expect(depth1.count == 2, "Expected 2 depth-1 arcs, got \(depth1.count)")
    expect(depth2.count == 2, "Expected 2 depth-2 arcs, got \(depth2.count)")

    let depth1Sweep = depth1.reduce(0.0) { $0 + $1.sweepRadians }
    expect(abs(depth1Sweep - 2.0 * Double.pi) < 0.001, "Depth-1 sweep must sum to 2π, got \(depth1Sweep)")
    for arc in arcs {
        expect((1...3).contains(arc.depth), "Arc depth out of bounds: \(arc.depth)")
        expect(arc.sweepRadians > 0 && arc.sweepRadians <= 2.0 * Double.pi + 0.001, "Invalid sweep \(arc.sweepRadians)")
    }

    let emptyRoot = StorageNode(url: base, name: "Empty", sizeBytes: 0, isDirectory: true)
    expect(VisualizationLayoutEngine.sunburstArcs(root: emptyRoot).isEmpty, "Empty root must yield no arcs")
}

// 2b. Storage X-Ray Keyboard Navigation & Accessibility Helpers
runSuite("2b. Storage X-Ray keyboard navigation & accessibility helpers") {
    let base = URL(fileURLWithPath: "/tmp/a11y")
    let a1 = StorageNode(url: base.appendingPathComponent("A/a1"), name: "a1", sizeBytes: 400_000_000, isDirectory: false, fileCount: 1)
    let a2 = StorageNode(url: base.appendingPathComponent("A/a2"), name: "a2", sizeBytes: 200_000_000, isDirectory: false, fileCount: 3)
    let dirA = StorageNode(url: base.appendingPathComponent("A"), name: "A", sizeBytes: 600_000_000, isDirectory: true, fileCount: 4, children: [a1, a2])
    let dirB = StorageNode(url: base.appendingPathComponent("B"), name: "B", sizeBytes: 300_000_000, isDirectory: true, fileCount: 2, children: [])
    let pkgInner = StorageNode(url: base.appendingPathComponent("Sample.app/Contents"), name: "Contents", sizeBytes: 50_000_000, isDirectory: true, fileCount: 1)
    let appPkg = StorageNode(url: base.appendingPathComponent("Sample.app"), name: "Sample.app", sizeBytes: 100_000_000, isDirectory: true, isPackage: true, fileCount: 1, children: [pkgInner])
    let root = StorageNode(url: base, name: "Root", sizeBytes: 1_000_000_000, isDirectory: true, fileCount: 7, children: [dirA, dirB, appPkg])

    // Treemap index traversal & wrap-around
    let rects = VisualizationLayoutEngine.squarifiedTreemap(
        nodes: [dirA, dirB, appPkg],
        in: CGRect(x: 0, y: 0, width: 600, height: 400)
    )
    expect(rects.count == 3, "Expected 3 treemap rects, got \(rects.count)")
    expect(VisualizationLayoutEngine.nextTreemapNode(in: rects, currentID: nil, step: 1)?.id == dirA.id, "Nil selection + forward should pick first treemap rect")
    expect(VisualizationLayoutEngine.nextTreemapNode(in: rects, currentID: nil, step: -1)?.id == appPkg.id, "Nil selection + backward should pick last treemap rect")
    expect(VisualizationLayoutEngine.nextTreemapNode(in: rects, currentID: dirA.id, step: 1)?.id == dirB.id, "Forward from dirA should pick dirB")
    expect(VisualizationLayoutEngine.nextTreemapNode(in: rects, currentID: appPkg.id, step: 1)?.id == dirA.id, "Forward from last rect must wrap to first")
    expect(VisualizationLayoutEngine.nextTreemapNode(in: rects, currentID: dirA.id, step: -1)?.id == appPkg.id, "Backward from first rect must wrap to last")

    // Sunburst sibling & ring-depth traversal
    let arcs = VisualizationLayoutEngine.sunburstArcs(root: root, maxDepth: 3)
    expect(VisualizationLayoutEngine.nextSunburstSibling(in: arcs, currentID: nil, step: 1)?.id == dirA.id, "Nil selection + forward should pick first depth-1 arc")
    expect(VisualizationLayoutEngine.nextSunburstSibling(in: arcs, currentID: dirA.id, step: 1)?.id == dirB.id, "Right from dirA should select dirB")
    expect(VisualizationLayoutEngine.nextSunburstSibling(in: arcs, currentID: appPkg.id, step: 1)?.id == dirA.id, "Right from last depth-1 arc must wrap to dirA")
    expect(VisualizationLayoutEngine.nextSunburstSibling(in: arcs, currentID: dirA.id, step: -1)?.id == appPkg.id, "Left from dirA must wrap to appPkg")

    // Ring-depth stepping (outer child ring and inner parent ring)
    expect(VisualizationLayoutEngine.stepSunburstDepth(in: arcs, currentID: dirA.id, deltaDepth: 1)?.id == a1.id, "Stepping outward from dirA should select its first child a1")
    expect(VisualizationLayoutEngine.nextSunburstSibling(in: arcs, currentID: a1.id, step: 1)?.id == a2.id, "Right from a1 at depth 2 should select a2")
    expect(VisualizationLayoutEngine.stepSunburstDepth(in: arcs, currentID: a2.id, deltaDepth: -1)?.id == dirA.id, "Stepping inward from a2 should return to parent dirA")
    expect(VisualizationLayoutEngine.stepSunburstDepth(in: arcs, currentID: dirB.id, deltaDepth: 1)?.id == dirB.id, "Stepping outward from leaf folder dirB must stay on dirB")
    expect(VisualizationLayoutEngine.stepSunburstDepth(in: arcs, currentID: dirA.id, deltaDepth: -1)?.id == dirA.id, "Stepping inward from depth-1 dirA must stay on dirA")

    // Drillability guards (folders vs files, packages, empty folders, synthetic Smaller Items)
    let syntheticSmaller = StorageNode(
        id: "\(base.path)/__smaller_items__",
        url: base,
        name: "Smaller Items (4)",
        sizeBytes: 12_000,
        isDirectory: true,
        isPackage: false,
        fileCount: 4,
        children: [a1]
    )
    expect(VisualizationLayoutEngine.isDrillable(dirA), "Non-empty folder dirA must be drillable")
    expect(!VisualizationLayoutEngine.isDrillable(a1), "Regular file must not be drillable")
    expect(!VisualizationLayoutEngine.isDrillable(dirB), "Empty folder must not be drillable")
    expect(!VisualizationLayoutEngine.isDrillable(appPkg), "App package must not be drillable")
    expect(!VisualizationLayoutEngine.isDrillable(syntheticSmaller), "Synthetic Smaller Items tile must never be drillable")

    // Empty-list safety
    expect(VisualizationLayoutEngine.nextTreemapNode(in: [], currentID: dirA.id, step: 1) == nil, "Empty treemap rects must safely return nil")
    expect(VisualizationLayoutEngine.nextSunburstSibling(in: [], currentID: dirA.id, step: 1) == nil, "Empty sunburst arcs sibling step must safely return nil")
    expect(VisualizationLayoutEngine.stepSunburstDepth(in: [], currentID: dirA.id, deltaDepth: 1) == nil, "Empty sunburst arcs depth step must safely return nil")

    // Accessibility label formatting (name, size, share %, item count, basket status)
    let labelA = VisualizationLayoutEngine.accessibilityLabel(for: dirA, fractionOfParent: 0.60, isInBasket: false)
    expect(labelA == "A, 600 MB, 60%, 4 items", "Unexpected accessibility label for dirA: \(labelA)")

    let labelTinyBasketed = VisualizationLayoutEngine.accessibilityLabel(for: a1, fractionOfParent: 0.004, isInBasket: true)
    expect(labelTinyBasketed == "a1, 400 MB, <1%, 1 item, in cleanup basket", "Unexpected accessibility label for basketed tiny item: \(labelTinyBasketed)")

    let labelMidShare = VisualizationLayoutEngine.accessibilityLabel(for: a2, fractionOfParent: 0.052, isInBasket: false)
    expect(labelMidShare == "a2, 200 MB, 5.2%, 3 items", "Unexpected accessibility label for mid-share item: \(labelMidShare)")
}

// 3. APFS Storage & Purgeable Space Clamping
runSuite("3. APFS storage & purgeable clamping") {
    // Sandbox case: importantAvailable == 0 must NEVER produce negative purgeable or inflated used
    let sandboxCase = SystemVitalsService.computeStorageMetrics(
        total: 245_107_195_904,
        strictFree: 20_439_040_000,
        importantAvailable: 0
    )
    expect(sandboxCase.purgeableBytes == 0, "Expected 0 purgeable when importantAvailable == 0, got \(sandboxCase.purgeableBytes)")
    expect(sandboxCase.strictFreeBytes == 20_439_040_000, "Strict free mismatch")
    expect(sandboxCase.usedBytes == (245_107_195_904 - 20_439_040_000), "Used bytes mismatch in sandbox fallback")

    // Normal macOS case: importantAvailable > strictFree yields positive purgeable
    let normalCase = SystemVitalsService.computeStorageMetrics(
        total: 245_000_000_000,
        strictFree: 20_000_000_000,
        importantAvailable: 35_000_000_000
    )
    expect(normalCase.purgeableBytes == 15_000_000_000, "Expected 15 GB purgeable, got \(normalCase.purgeableBytes)")
    expect(normalCase.usedBytes == 210_000_000_000, "Expected 210 GB used, got \(normalCase.usedBytes)")
    expect(normalCase.availableWithPurgeableBytes == 35_000_000_000, "Available with purgeable mismatch")
}

// 4. Apple Silicon AppleSmartBattery Parsing
runSuite("4. Apple Silicon AppleSmartBattery math & fallback") {
    let m4Dict: [String: Any] = [
        "CurrentCapacity": 78,
        "MaxCapacity": 100, // Apple Silicon reports 100%, NOT mAh!
        "AppleRawMaxCapacity": 4420,
        "DesignCapacity": 4558,
        "CycleCount": 52,
        "Voltage": 11800,
        "InstantAmperage": NSNumber(value: Int64(-650)),
        "Temperature": 3045,
        "IsCharging": false,
        "ExternalConnected": false
    ]
    let parsed = BatteryTelemetryService.parseAppleSmartBattery(ioregDict: m4Dict, iopsDict: nil)
    expect(parsed.isPresent && !parsed.isTelemetryRestricted, "Battery should be present")
    expect(parsed.chargePercent == 78, "Expected 78% charge, got \(parsed.chargePercent)")
    let expectedHealth = (4420.0 / 4558.0) * 100.0
    expect(abs(parsed.healthPercent - expectedHealth) < 0.05, "Expected ~\(expectedHealth)% health, got \(parsed.healthPercent)")
    expect(abs(parsed.wattage - (-7.67)) < 0.05, "Expected ~-7.67W draw, got \(parsed.wattage)")
    expect(abs((parsed.temperatureCelsius ?? 0) - 30.45) < 0.05, "Expected 30.45C temp, got \(String(describing: parsed.temperatureCelsius))")

    let restricted = BatteryTelemetryService.parseAppleSmartBattery(ioregDict: nil, iopsDict: nil)
    expect(!restricted.isPresent && restricted.isTelemetryRestricted, "Nil dicts must report telemetry restricted")
}

// 5. PrescriptionEngine Diagnoses
runSuite("5. PrescriptionEngine diagnosis logic") {
    let stressedVitals = SystemVitalsSnapshot(
        chipBrand: "Apple M4",
        memory: MemoryBreakdown(
            totalBytes: 17_179_869_184,
            appBytes: 9_000_000_000,
            wiredBytes: 3_000_000_000,
            compressedBytes: 2_500_000_000,
            cachedFilesBytes: 2_000_000_000,
            freeBytes: 600_000_000,
            swapUsedBytes: 2_900_000_000,
            swapTotalBytes: 4_294_967_296,
            pressureLevel: .warning
        ),
        storage: StorageVolumeMetrics(
            totalBytes: 245_000_000_000,
            usedBytes: 225_000_000_000,
            purgeableBytes: 0,
            strictFreeBytes: 20_000_000_000
        ),
        thermalState: .serious
    )
    let report = PrescriptionEngine.evaluate(
        vitals: stressedVitals,
        battery: BatteryVitals(),
        processes: [],
        cleanupGroups: [],
        orphans: [],
        launchAgents: []
    )
    expect(report.healthScore < 70, "Stressed M4 should score < 70, got \(report.healthScore)")
    expect(report.prescriptions.contains(where: { $0.id == "rx.storage.headroom" }), "Missing SSD headroom prescription")
    expect(report.prescriptions.contains(where: { $0.id == "rx.thermal.throttle" }), "Missing thermal throttling prescription")

    // Healthy high-cache reassurance
    let healthyCached = SystemVitalsSnapshot(
        chipBrand: "Apple M4",
        memory: MemoryBreakdown(
            totalBytes: 17_179_869_184,
            appBytes: 5_000_000_000,
            wiredBytes: 2_000_000_000,
            compressedBytes: 500_000_000,
            cachedFilesBytes: 7_000_000_000,
            freeBytes: 2_600_000_000,
            swapUsedBytes: 0,
            swapTotalBytes: 0,
            pressureLevel: .normal
        ),
        storage: StorageVolumeMetrics(totalBytes: 245_000_000_000, usedBytes: 120_000_000_000, purgeableBytes: 5_000_000_000, strictFreeBytes: 120_000_000_000),
        thermalState: .nominal
    )
    let healthyReport = PrescriptionEngine.evaluate(
        vitals: healthyCached,
        battery: BatteryVitals(),
        processes: [],
        cleanupGroups: [],
        orphans: [],
        launchAgents: []
    )
    expect(healthyReport.healthScore >= 95, "Healthy cached system should score >= 95, got \(healthyReport.healthScore)")
    expect(healthyReport.narrativeRx.lowercased().contains("file cache"), "Expected healthy file cache reassurance in narrativeRx")
}

// 6. LaunchAgent Plist Parser
runSuite("6. LaunchAgent plist parser & broken-target detection") {
    let plistDict: [String: Any] = [
        "Label": "com.vendor.missinghelper",
        "ProgramArguments": ["/Applications/DeletedApp.app/Contents/MacOS/Helper", "--daemon"],
        "RunAtLoad": true,
        "KeepAlive": true
    ]
    let data = try! PropertyListSerialization.data(fromPropertyList: plistDict, format: .xml, options: 0)
    let url = URL(fileURLWithPath: "/Users/test/Library/LaunchAgents/com.vendor.missinghelper.plist")
    let parsed = StartupAgentsService.parseLaunchAgentPlist(
        data: data,
        url: url,
        scope: .userAgent,
        isEnabled: true,
        runningPathsAndNames: [],
        fileExistsChecker: { _ in false }
    )
    expect(parsed != nil, "Expected parsed LaunchAgentItem")
    expect(parsed?.runAtLoad == true, "Expected runAtLoad == true")
    expect(parsed?.keepAlive == true, "Expected keepAlive == true")
    expect(parsed?.isBrokenTarget == true, "Expected broken target when binary missing")
    expect(parsed?.vendorName == "Vendor", "Expected vendorName 'Vendor', got \(parsed?.vendorName ?? "nil")")
}

// 7. SafeRemediationService Protected Paths & Protected PIDs
runSuite("7. SafeRemediationService & Process protection guardrails") {
    let fakeHome = URL(fileURLWithPath: "/Users/testuser")
    let forbidden: [URL] = [
        URL(fileURLWithPath: "/"),
        URL(fileURLWithPath: "/System"),
        URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app"),
        URL(fileURLWithPath: "/Applications"),
        fakeHome,
        fakeHome.appendingPathComponent("Documents"),
        fakeHome.appendingPathComponent("Desktop"),
        fakeHome.appendingPathComponent("Library"),
        fakeHome.appendingPathComponent("Library/Caches/com.apple.Safari"),
        fakeHome.appendingPathComponent(".ssh/id_ed25519")
    ]
    for url in forbidden {
        expect(!SafeRemediationService.isSafeToTrash(url, homeDirectory: fakeHome), "Forbidden path mistakenly allowed: \(url.path)")
    }

    let safeFile = fakeHome.appendingPathComponent("Downloads/OldInstaller.dmg")
    expect(SafeRemediationService.isSafeToTrash(safeFile, homeDirectory: fakeHome), "Safe download file should be allowed")

    expect(ProcessMonitorService.isProtectedProcess(pid: 1, uid: 0, name: "launchd"), "PID 1 must be protected")
    expect(ProcessMonitorService.isProtectedProcess(pid: 200, uid: 88, name: "WindowServer"), "WindowServer must be protected")
    expect(!ProcessMonitorService.isProtectedProcess(pid: 99999, uid: 501, name: "node", selfPID: 12345), "User node process should be controllable")
}

// 8. Live Darwin Telemetry Smoke Test (portable across Macs and CI runners)
runSuite("8. Live Darwin telemetry smoke test (macOS host)") {
    let vitalsSvc = SystemVitalsService()
    Thread.sleep(forTimeInterval: 0.15)
    let snap = vitalsSvc.sample()
    expect(snap.totalCores >= 1, "Expected >= 1 CPU core, got \(snap.totalCores)")
    expect(snap.memory.totalBytes >= 1_000_000_000, "Expected >= 1 GB RAM, got \(snap.memory.totalBytes)")
    expect(snap.storage.totalBytes > 1_000_000_000, "Expected > 1 GB storage volume, got \(snap.storage.totalBytes)")

    let procSvc = ProcessMonitorService()
    let procs = procSvc.sampleProcesses()
    expect(procs.count > 10, "Expected > 10 live processes, got \(procs.count)")

    let netSvc = NetworkMonitorService()
    let netSnap = netSvc.sample(includePorts: true)
    expect(netSnap.downloadBytesPerSec >= 0 && netSnap.uploadBytesPerSec >= 0, "Invalid network rates")
    print("  Live macOS readout: \(snap.chipBrand) (\(snap.pCoreCount)P+\(snap.eCoreCount)E, \(snap.totalCores) cores), RAM \(ByteFormatterHelper.formatMemory(snap.memory.totalBytes)), Swap \(ByteFormatterHelper.formatMemory(snap.memory.swapUsedBytes)), SSD Free \(ByteFormatterHelper.formatBytes(snap.storage.strictFreeBytes)) / \(ByteFormatterHelper.formatBytes(snap.storage.totalBytes)), Processes \(procs.count), Ports \(netSnap.listeningPorts.count)")
}

// 9. Complete App Uninstaller Guardrails & AssociatedAppFile Models
runSuite("9. App Uninstaller guardrails & AssociatedAppFile models") {
    let fakeHome = URL(fileURLWithPath: "/Users/testuser")

    // Allowed third-party app bundles & associated user library artifacts
    let allowedTargets: [URL] = [
        URL(fileURLWithPath: "/Applications/ThirdParty.app"),
        fakeHome.appendingPathComponent("Applications/ThirdParty.app"),
        fakeHome.appendingPathComponent("Library/Preferences/com.vendor.thirdparty.plist"),
        fakeHome.appendingPathComponent("Library/LaunchAgents/com.vendor.thirdparty.helper.plist"),
        fakeHome.appendingPathComponent("Library/Application Support/ThirdParty"),
        fakeHome.appendingPathComponent("Library/Caches/com.vendor.thirdparty")
    ]
    for url in allowedTargets {
        expect(SafeRemediationService.isSafeToTrash(url, homeDirectory: fakeHome), "Third-party uninstall target should be allowed: \(url.path)")
    }

    // Strictly blocked system roots, Apple system apps, and Mac Medic itself
    let blockedTargets: [URL] = [
        URL(fileURLWithPath: "/Applications"),
        fakeHome.appendingPathComponent("Applications"),
        URL(fileURLWithPath: "/System/Applications/Safari.app"),
        URL(fileURLWithPath: "/Applications/Mac Medic.app"),
        fakeHome.appendingPathComponent("Downloads/Mac Medic/Mac Medic.app"),
        fakeHome.appendingPathComponent("Downloads/Mac Medic/Mac Medic.app/Contents/MacOS/MacMedicApp"),
        fakeHome.appendingPathComponent("Library/Preferences/com.apple.Safari.plist"),
        fakeHome.appendingPathComponent("Library/LaunchAgents")
    ]
    for url in blockedTargets {
        expect(!SafeRemediationService.isSafeToTrash(url, homeDirectory: fakeHome), "Protected target mistakenly allowed: \(url.path)")
    }

    // AppFileKind coverage
    expect(AppFileKind.allCases.count == 5, "Expected 5 AppFileKind cases, got \(AppFileKind.allCases.count)")
    expect(AppFileKind.appBundle.id == "Application Bundle", "Unexpected appBundle id: \(AppFileKind.appBundle.id)")
    expect(AppFileKind.supportData.id == "App Data & Containers", "Unexpected supportData id: \(AppFileKind.supportData.id)")
    expect(AppFileKind.cachesAndLogs.id == "Caches & Logs", "Unexpected cachesAndLogs id: \(AppFileKind.cachesAndLogs.id)")
    expect(AppFileKind.preferencesAndState.id == "Preferences & Saved State", "Unexpected preferencesAndState id: \(AppFileKind.preferencesAndState.id)")
    expect(AppFileKind.launchHelpers.id == "Login & Background Helpers", "Unexpected launchHelpers id: \(AppFileKind.launchHelpers.id)")

    // AssociatedAppFile & InstalledAppFootprint helpers
    let appURL = URL(fileURLWithPath: "/Applications/ThirdParty.app")
    let supportURL = fakeHome.appendingPathComponent("Library/Application Support/ThirdParty")
    let cacheURL = fakeHome.appendingPathComponent("Library/Caches/com.vendor.thirdparty")
    let files: [AssociatedAppFile] = [
        AssociatedAppFile(url: appURL, kind: .appBundle, sizeBytes: 400_000_000),
        AssociatedAppFile(url: supportURL, kind: .supportData, sizeBytes: 150_000_000),
        AssociatedAppFile(url: cacheURL, kind: .cachesAndLogs, sizeBytes: 50_000_000)
    ]
    expect(files[0].id == appURL.path, "AssociatedAppFile.id should equal url.path")

    let opened120DaysAgo = Calendar.current.date(byAdding: .day, value: -120, to: Date())
    let footprint = InstalledAppFootprint(
        name: "ThirdParty",
        bundleURL: appURL,
        bundleIdentifier: "com.vendor.thirdparty",
        version: "2.4.1",
        architecture: .appleSilicon,
        appBundleBytes: 400_000_000,
        supportAndContainerBytes: 150_000_000,
        cacheBytes: 50_000_000,
        associatedFiles: files,
        lastOpenedDate: opened120DaysAgo,
        isAppleSystemApp: false
    )
    expect(footprint.totalBytes == 600_000_000, "Expected 600 MB totalBytes, got \(footprint.totalBytes)")
    expect(footprint.associatedFiles.count == 3, "Expected 3 associatedFiles")
    if let days = footprint.daysSinceOpened {
        expect((119...121).contains(days), "Expected daysSinceOpened ~120, got \(days)")
    } else {
        expect(false, "Expected non-nil daysSinceOpened when lastOpenedDate is set")
    }

    let neverOpened = InstalledAppFootprint(
        name: "NeverOpened",
        bundleURL: URL(fileURLWithPath: "/Applications/NeverOpened.app"),
        bundleIdentifier: "com.vendor.never",
        version: "1.0",
        architecture: .universal,
        appBundleBytes: 10_000_000,
        supportAndContainerBytes: 0,
        cacheBytes: 0
    )
    expect(neverOpened.daysSinceOpened == nil, "Expected nil daysSinceOpened when lastOpenedDate is nil")

    let futureOpened = InstalledAppFootprint(
        name: "FutureClock",
        bundleURL: URL(fileURLWithPath: "/Applications/Future.app"),
        bundleIdentifier: "com.vendor.future",
        version: "1.0",
        architecture: .appleSilicon,
        appBundleBytes: 10_000_000,
        supportAndContainerBytes: 0,
        cacheBytes: 0,
        lastOpenedDate: Date().addingTimeInterval(86_400 * 5)
    )
    expect(futureOpened.daysSinceOpened == 0, "Future lastOpenedDate should clamp daysSinceOpened to 0, got \(String(describing: futureOpened.daysSinceOpened))")
}

// 10. QA End-to-End Filesystem Scan, Symlink Loop Safety, Extended Guardrails & Shortcuts
runSuite("10. QA E2E storage scanner, symlink loop safety, guardrails & shortcuts") {
    let fm = FileManager.default
    let fakeHome = URL(fileURLWithPath: "/Users/testuser")

    // Extended protected paths (Apple Utilities + Mail/Messages/Keychains/Safari)
    let extraForbidden: [URL] = [
        URL(fileURLWithPath: "/Applications/Utilities"),
        URL(fileURLWithPath: "/Applications/Utilities/Terminal.app"),
        fakeHome.appendingPathComponent("Library/Keychains"),
        fakeHome.appendingPathComponent("Library/Keychains/login.keychain-db"),
        fakeHome.appendingPathComponent("Library/Mail"),
        fakeHome.appendingPathComponent("Library/Mail/V10/MailData"),
        fakeHome.appendingPathComponent("Library/Messages"),
        fakeHome.appendingPathComponent("Library/Safari")
    ]
    for url in extraForbidden {
        expect(!SafeRemediationService.isSafeToTrash(url, homeDirectory: fakeHome), "Extra protected path mistakenly allowed: \(url.path)")
    }

    // Keyboard shortcuts must be 1..7 sequentially matching MedicSection.allCases (sidebar order)
    let expectedKeys: [Character] = ["1", "2", "3", "4", "5", "6", "7"]
    let actualKeys = MedicSection.allCases.map(\.shortcutKey)
    expect(actualKeys == expectedKeys, "MedicSection shortcut keys out of order: \(actualKeys)")
    expect(MedicSection.allCases[2] == .applications && MedicSection.applications.shortcutKey == "3", "App Uninstaller should be ⌘3")
    expect(MedicSection.allCases[3] == .cleanup && MedicSection.cleanup.shortcutKey == "4", "Quick Clean should be ⌘4")
    expect(MedicSection.allCases[4] == .processes && MedicSection.processes.shortcutKey == "5", "Speed & Memory should be ⌘5")

    // Corrupt plist & com.apple.* filtering resilience
    let corruptData = Data("not a valid plist <broken".utf8)
    let badURL = URL(fileURLWithPath: "/tmp/corrupt.plist")
    expect(
        StartupAgentsService.parseLaunchAgentPlist(
            data: corruptData,
            url: badURL,
            scope: .userAgent,
            isEnabled: true,
            runningPathsAndNames: [],
            fileExistsChecker: { _ in true }
        ) == nil,
        "Corrupt plist must safely return nil"
    )
    let applePlist = try! PropertyListSerialization.data(fromPropertyList: ["Label": "com.apple.test"], format: .xml, options: 0)
    expect(
        StartupAgentsService.parseLaunchAgentPlist(
            data: applePlist,
            url: URL(fileURLWithPath: "/tmp/com.apple.test.plist"),
            scope: .userAgent,
            isEnabled: true,
            runningPathsAndNames: [],
            fileExistsChecker: { _ in true }
        ) == nil,
        "com.apple.* LaunchAgent must be skipped"
    )

    // Real filesystem StorageScannerService fixture with symlink loop + .app bundle + installer file
    let tempRoot = URL(fileURLWithPath: "/tmp/MacMedicQA_\(UUID().uuidString)", isDirectory: true)
    defer { try? fm.removeItem(at: tempRoot) }
    try! fm.createDirectory(at: tempRoot.appendingPathComponent("Downloads"), withIntermediateDirectories: true)
    try! fm.createDirectory(at: tempRoot.appendingPathComponent("Sample.app/Contents/MacOS"), withIntermediateDirectories: true)

    let payload = Data(repeating: 0x41, count: 65_536) // 64 KB
    try! payload.write(to: tempRoot.appendingPathComponent("Downloads/TestInstaller.dmg"))
    try! payload.write(to: tempRoot.appendingPathComponent("Sample.app/Contents/MacOS/Sample"))
    // Intentional circular symlink loop back to tempRoot
    try? fm.createSymbolicLink(at: tempRoot.appendingPathComponent("Downloads/loop_to_root"), withDestinationURL: tempRoot)

    let sem = DispatchSemaphore(value: 0)
    var scanResult: StorageScanResult?
    Task {
        let scanner = StorageScannerService()
        scanResult = await scanner.scan(
            rootURL: tempRoot,
            includeHiddenAndLibrary: true,
            largeFileThresholdBytes: 32_768
        )
        sem.signal()
    }
    let waited = sem.wait(timeout: .now() + 10.0)
    expect(waited == .success, "StorageScannerService timed out (possible symlink loop!)")
    if let res = scanResult {
        expect(res.root.sizeBytes >= 65_536, "Expected >= 64 KB scanned, got \(res.root.sizeBytes)")
        expect(res.largeFiles.contains(where: { $0.name == "TestInstaller.dmg" && $0.isInstaller }), "Expected TestInstaller.dmg flagged as large installer")
        expect(res.root.children.contains(where: { $0.name == "Sample.app" && $0.isPackage && $0.children.isEmpty }), "Expected Sample.app collapsed as single leaf package node")
    }
}

if failures.isEmpty {
    print("\nALL 11 VERIFICATION SUITES PASSED.")
    exit(0)
} else {
    fputs("\nVERIFICATION FAILED WITH \(failures.count) FAILURE(S).\n", stderr)
    exit(1)
}
