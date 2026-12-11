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

// 11. Strict Bundle ID Validation, Cross-App Exclusion & Bundle URL Verification
runSuite("11. Bundle ID validation, cross-app ownership exclusion & bundle URL verification") {
    let fm = FileManager.default
    let fakeHome = URL(fileURLWithPath: "/Users/testuser")

    // 11a. Reverse-DNS bundle ID validation
    let validIDs = [
        "com.vendor.normalapp",
        "io.my-org.my_app.helper",
        "com.example.App123"
    ]
    for bid in validIDs {
        expect(AppFootprintService.isValidMatchableBundleID(bid), "Expected valid matchable bundle ID: \(bid)")
    }

    let invalidIDs = [
        "",
        "com",
        "com.example",
        "com..app",
        ".com.example.app",
        "com.example.app.",
        "com.example.bad app",
        "com.example.bad/app",
        "com.apple",
        "com.apple.Safari",
        "com.macmedic.app",
        "com.macmedic.app.helper",
        "org.homebrew.tool",
        "com.microsoft.vscode"
    ]
    for bid in invalidIDs {
        expect(!AppFootprintService.isValidMatchableBundleID(bid), "Expected rejected bundle ID: \(bid)")
    }

    // 11b. com.macmedic.app ~/Library self-protection
    let macMedicLibraryTargets: [URL] = [
        fakeHome.appendingPathComponent("Library/Application Support/com.macmedic.app"),
        fakeHome.appendingPathComponent("Library/Application Support/com.macmedic.app/state.json"),
        fakeHome.appendingPathComponent("Library/Preferences/com.macmedic.app.plist"),
        fakeHome.appendingPathComponent("Library/Caches/com.macmedic.app"),
        fakeHome.appendingPathComponent("Library/Group Containers/group.com.macmedic.app"),
        fakeHome.appendingPathComponent("Library/Group Containers/TEAMID.com.macmedic.app"),
        fakeHome.appendingPathComponent("Library/LaunchAgents/com.macmedic.app.helper.plist")
    ]
    for url in macMedicLibraryTargets {
        expect(!SafeRemediationService.isSafeToTrash(url, homeDirectory: fakeHome), "Mac Medic ~/Library path mistakenly allowed: \(url.path)")
    }

    // 11c. Running process bundleURL verification
    let tempHome = URL(fileURLWithPath: "/tmp/MacMedicBundleIDTest_\(UUID().uuidString)", isDirectory: true)
    defer { try? fm.removeItem(at: tempHome) }
    let appsDir = tempHome.appendingPathComponent("Applications", isDirectory: true)
    let libDir = tempHome.appendingPathComponent("Library", isDirectory: true)
    let supportDir = libDir.appendingPathComponent("Application Support", isDirectory: true)
    let cachesDir = libDir.appendingPathComponent("Caches", isDirectory: true)
    let prefsDir = libDir.appendingPathComponent("Preferences", isDirectory: true)
    let groupDir = libDir.appendingPathComponent("Group Containers", isDirectory: true)
    let launchAgentsDir = libDir.appendingPathComponent("LaunchAgents", isDirectory: true)

    for dir in [appsDir, supportDir, cachesDir, prefsDir, groupDir, launchAgentsDir] {
        try! fm.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    func createDummyApp(fileName: String, bundleID: String, cfBundleName: String) -> URL {
        let appURL = appsDir.appendingPathComponent(fileName, isDirectory: true)
        let contentsURL = appURL.appendingPathComponent("Contents", isDirectory: true)
        try! fm.createDirectory(at: contentsURL, withIntermediateDirectories: true)
        let plist: [String: Any] = [
            "CFBundleIdentifier": bundleID,
            "CFBundleName": cfBundleName,
            "CFBundleShortVersionString": "1.0"
        ]
        let data = try! PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try! data.write(to: contentsURL.appendingPathComponent("Info.plist"))
        return appURL
    }

    let broadOneURL = createDummyApp(fileName: "BroadOne.app", bundleID: "com", cfBundleName: "BroadOne")
    let broadTwoURL = createDummyApp(fileName: "BroadTwo.app", bundleID: "com.example", cfBundleName: "BroadTwo")
    let collidingAURL = createDummyApp(fileName: "CollidingA.app", bundleID: "com.example.markerapp", cfBundleName: "SharedName")
    let collidingBURL = createDummyApp(fileName: "CollidingB.app", bundleID: "com.example.markerapp", cfBundleName: "SharedName")
    let suiteMainURL = createDummyApp(fileName: "SuiteMain.app", bundleID: "com.vendor.suite", cfBundleName: "SuiteMain")
    let suiteHelperURL = createDummyApp(fileName: "SuiteHelper.app", bundleID: "com.vendor.suite.helper", cfBundleName: "SuiteHelper")
    let normalAppURL = createDummyApp(fileName: "NormalApp.app", bundleID: "com.vendor.normalapp", cfBundleName: "NormalApp")

    // Verify SafeRemediationService.matchesTargetBundleURL including symlink resolution
    let symlinkAppURL = tempHome.appendingPathComponent("NormalAppLink.app")
    try? fm.createSymbolicLink(at: symlinkAppURL, withDestinationURL: normalAppURL)
    expect(SafeRemediationService.matchesTargetBundleURL(runningBundleURL: normalAppURL, targetBundleURL: normalAppURL), "Identical bundle URLs must match")
    expect(SafeRemediationService.matchesTargetBundleURL(runningBundleURL: symlinkAppURL, targetBundleURL: normalAppURL), "Symlinked bundle URL to same app must match")
    expect(!SafeRemediationService.matchesTargetBundleURL(runningBundleURL: collidingBURL, targetBundleURL: collidingAURL), "Different bundle URLs must NOT match")
    expect(!SafeRemediationService.matchesTargetBundleURL(runningBundleURL: nil, targetBundleURL: normalAppURL), "Nil running bundle URL must NOT match")

    // Marker ~/Library fixtures
    let markerPayload = Data("marker".utf8)
    func createDirMarker(_ dir: URL, name: String) {
        let target = dir.appendingPathComponent(name, isDirectory: true)
        try! fm.createDirectory(at: target, withIntermediateDirectories: true)
        try! markerPayload.write(to: target.appendingPathComponent("data.bin"))
    }
    func createFileMarker(_ dir: URL, name: String) {
        try! markerPayload.write(to: dir.appendingPathComponent(name))
    }

    createDirMarker(supportDir, name: "com.example.markerapp")
    createDirMarker(supportDir, name: "SharedName")
    createDirMarker(cachesDir, name: "com.example.markerapp")
    createFileMarker(prefsDir, name: "com.example.markerapp.plist")

    createDirMarker(supportDir, name: "com.vendor.suite")
    createDirMarker(supportDir, name: "com.vendor.suite.helper")
    createFileMarker(prefsDir, name: "com.vendor.suite.helper.plist")

    createDirMarker(supportDir, name: "com.vendor.normalapp")
    createDirMarker(cachesDir, name: "com.vendor.normalapp")
    createFileMarker(prefsDir, name: "com.vendor.normalapp.plist")
    createDirMarker(groupDir, name: "group.com.vendor.normalapp")
    createFileMarker(launchAgentsDir, name: "com.vendor.normalapp.helper.plist")

    let sem = DispatchSemaphore(value: 0)
    var scannedApps: [InstalledAppFootprint] = []
    Task {
        let svc = AppFootprintService()
        let result = await svc.scanAppsAndOrphans(
            homeDirectory: tempHome,
            appRoots: [appsDir],
            systemAppRoots: []
        )
        scannedApps = result.apps
        sem.signal()
    }
    let waited = sem.wait(timeout: .now() + 10.0)
    expect(waited == .success, "AppFootprintService.scanAppsAndOrphans timed out")

    func footprint(for url: URL) -> InstalledAppFootprint? {
        let targetPath = url.standardizedFileURL.resolvingSymlinksInPath().path
        return scannedApps.first { $0.bundleURL.standardizedFileURL.resolvingSymlinksInPath().path == targetPath }
    }

    if let broadOne = footprint(for: broadOneURL) {
        expect(broadOne.relatedPaths.isEmpty && broadOne.cachePaths.isEmpty && broadOne.associatedFiles.count == 1,
               "Broad bundle ID 'com' must produce zero ~/Library matches, got \(broadOne.associatedFiles.count - 1)")
    } else {
        expect(false, "Expected BroadOne.app in scan results")
    }

    if let broadTwo = footprint(for: broadTwoURL) {
        expect(broadTwo.relatedPaths.isEmpty && broadTwo.cachePaths.isEmpty && broadTwo.associatedFiles.count == 1,
               "Two-segment bundle ID 'com.example' must produce zero ~/Library matches, got \(broadTwo.associatedFiles.count - 1)")
    } else {
        expect(false, "Expected BroadTwo.app in scan results")
    }

    for (label, url) in [("CollidingA", collidingAURL), ("CollidingB", collidingBURL)] {
        if let colliding = footprint(for: url) {
            expect(colliding.relatedPaths.isEmpty && colliding.cachePaths.isEmpty && colliding.associatedFiles.count == 1,
                   "\(label) with colliding bundle ID/name must not claim shared ~/Library entries, got \(colliding.associatedFiles.count - 1)")
        } else {
            expect(false, "Expected \(label).app in scan results")
        }
    }

    if let suiteMain = footprint(for: suiteMainURL) {
        let names = Set(suiteMain.associatedFiles.filter { $0.kind != .appBundle }.map { $0.url.lastPathComponent })
        expect(names.contains("com.vendor.suite"), "SuiteMain should still match its own com.vendor.suite folder")
        expect(!names.contains("com.vendor.suite.helper"), "SuiteMain must not claim SuiteHelper's Application Support folder")
        expect(!names.contains("com.vendor.suite.helper.plist"), "SuiteMain must not claim SuiteHelper's plist")
    } else {
        expect(false, "Expected SuiteMain.app in scan results")
    }

    if let suiteHelper = footprint(for: suiteHelperURL) {
        let names = Set(suiteHelper.associatedFiles.filter { $0.kind != .appBundle }.map { $0.url.lastPathComponent })
        expect(names.contains("com.vendor.suite.helper"), "SuiteHelper should match its own Application Support folder")
        expect(names.contains("com.vendor.suite.helper.plist"), "SuiteHelper should match its own Preferences plist")
        expect(!names.contains("com.vendor.suite"), "SuiteHelper must not claim SuiteMain's folder")
    } else {
        expect(false, "Expected SuiteHelper.app in scan results")
    }

    if let normalApp = footprint(for: normalAppURL) {
        let names = Set(normalApp.associatedFiles.filter { $0.kind != .appBundle }.map { $0.url.lastPathComponent })
        let expectedNames: Set<String> = [
            "com.vendor.normalapp",
            "com.vendor.normalapp.plist",
            "group.com.vendor.normalapp",
            "com.vendor.normalapp.helper.plist"
        ]
        expect(expectedNames.isSubset(of: names), "NormalApp missing expected ~/Library matches: \(names)")
        expect(normalApp.associatedFiles.count == 6, "Expected 6 associated files (1 bundle + 5 library entries) for NormalApp, got \(normalApp.associatedFiles.count)")
    } else {
        expect(false, "Expected NormalApp.app in scan results")
    }
}

if failures.isEmpty {
    print("\nALL 11 VERIFICATION SUITES PASSED.")
    exit(0)
} else {
    fputs("\nVERIFICATION FAILED WITH \(failures.count) FAILURE(S).\n", stderr)
    exit(1)
}
