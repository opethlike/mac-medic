import Foundation
import SwiftUI
import AppKit
import MacMedicCore

enum StorageVisualMode: String, CaseIterable, Identifiable {
    case treemap = "Treemap"
    case sunburst = "Sunburst"
    case categories = "Categories"
    case largeFiles = "Large & Stale"

    var id: String { rawValue }
}

enum ProcessFilterMode: String, CaseIterable, Identifiable {
    case all = "All"
    case appsOnly = "Apps"
    case highImpact = "High Impact"

    var id: String { rawValue }
}

enum ProcessSortField: String, CaseIterable {
    case memory = "Memory"
    case cpu = "CPU %"
    case threads = "Threads"
    case name = "Name"
}

struct QuitAppTarget: Equatable {
    let bundleIdentifier: String
    let bundleURL: URL
}

struct PendingTrashConfirmation: Identifiable {
    let id = UUID()
    let title: String
    let explanation: String
    let urls: [URL]
    let estimatedSizes: [URL: UInt64]
    let totalBytes: UInt64
    let appsToQuit: [QuitAppTarget]
    let onComplete: () -> Void

    init(
        title: String,
        explanation: String,
        urls: [URL],
        estimatedSizes: [URL: UInt64],
        totalBytes: UInt64,
        appsToQuit: [QuitAppTarget] = [],
        onComplete: @escaping () -> Void
    ) {
        self.title = title
        self.explanation = explanation
        self.urls = urls
        self.estimatedSizes = estimatedSizes
        self.totalBytes = totalBytes
        self.appsToQuit = appsToQuit
        self.onComplete = onComplete
    }
}

struct PendingProcessConfirmation: Identifiable {
    let id = UUID()
    let process: ProcessRecord
    let force: Bool
}

@MainActor
final class MedicStore: ObservableObject {
    // Navigation & Global UI State
    @Published var selectedSection: MedicSection = .checkup
    @Published var toastMessage: String?
    @Published var toastIsError: Bool = false
    @Published var pendingTrash: PendingTrashConfirmation?
    @Published var pendingProcessAction: PendingProcessConfirmation?
    @Published var isRunningFullCheckup: Bool = false

    // Live Telemetry
    @Published var vitals: SystemVitalsSnapshot = SystemVitalsSnapshot()
    @Published var battery: BatteryVitals = BatteryVitals()
    @Published var network: NetworkSnapshot = NetworkSnapshot()
    @Published var processes: [ProcessRecord] = []
    @Published var checkupReport: CheckupReport = CheckupReport()

    // Rolling 60-sample sparklines
    @Published var cpuHistory: [Double] = Array(repeating: 0, count: 30)
    @Published var memoryHistory: [Double] = Array(repeating: 0, count: 30)
    @Published var netDownHistory: [Double] = Array(repeating: 0, count: 30)
    @Published var netUpHistory: [Double] = Array(repeating: 0, count: 30)

    // Storage X-Ray
    @Published var storageVisualMode: StorageVisualMode = .treemap
    @Published var storageTargetURL: URL = FileManager.default.homeDirectoryForCurrentUser
    @Published var storageScanResult: StorageScanResult?
    @Published var isScanningStorage: Bool = false
    @Published var storageProgress: StorageScanProgress = StorageScanProgress()
    @Published var breadcrumbStack: [StorageNode] = []
    @Published var hoveredStorageNode: StorageNode?
    @Published var selectedStorageNode: StorageNode?
    @Published var largeFileMinMB: Int = 50
    @Published var largeFilesStaleOnly: Bool = false
    @Published var selectedLargeFilePaths: Set<String> = []
    @Published var cleanupBasket: [StorageNode] = []

    // Processes & Speed
    @Published var processSearch: String = ""
    @Published var processFilter: ProcessFilterMode = .all
    @Published var processSort: ProcessSortField = .memory
    @Published var selectedProcessPID: Int32?
    @Published var selectedProcessPIDsForBatchQuit: Set<Int32> = []
    @Published var showAllBackgroundProcesses: Bool = false
    @Published var speedSubTab: Int = 0

    // Applications & App Uninstaller
    @Published var appsTabIndex: Int = 0 // 0 = Installed Apps, 1 = Deleted App Leftovers
    @Published var installedApps: [InstalledAppFootprint] = []
    @Published var orphanedLeftovers: [OrphanedLeftover] = []
    @Published var isScanningApps: Bool = false
    @Published var appSearch: String = ""
    @Published var appOnlyRosetta: Bool = false
    @Published var appSizeOrUsageFilter: Int = 0 // 0=All, 1=Large >500MB, 2=Unused 90d+, 3=Intel/Rosetta
    @Published var selectedAppID: String?
    @Published var selectedBatchAppIDs: Set<String> = []
    @Published var selectedUninstallFilePaths: Set<String> = []
    @Published var collapsedAppFileKinds: Set<AppFileKind> = []
    @Published var selectedOrphanPaths: Set<String> = []

    // Safe Junk Cleanup Rx
    @Published var cleanupGroups: [CleanupGroup] = []
    @Published var isScanningCleanup: Bool = false

    // Startup Agents
    @Published var launchAgents: [LaunchAgentItem] = []
    @Published var isScanningStartup: Bool = false
    @Published var startupScopeFilter: LaunchAgentScope? = nil

    // Network Ping
    @Published var isPingingNetwork: Bool = false

    // Services
    private let vitalsService = SystemVitalsService()
    private let batteryService = BatteryTelemetryService()
    private let processService = ProcessMonitorService()
    private let storageService = StorageScannerService()
    private let appService = AppFootprintService()
    private let cleanupService = JunkCleanupService()
    private let startupService = StartupAgentsService()
    private let networkService = NetworkMonitorService()
    private let remediationService = SafeRemediationService()

    private var telemetryTask: Task<Void, Never>?
    private var storageTask: Task<Void, Never>?
    private var tickCounter: Int = 0
    private var isPollingTelemetry: Bool = false

    init(autoStart: Bool = true) {
        if autoStart {
            startLiveTelemetry()
            Task {
                await runFullCheckup()
            }
        }
    }

    var currentDrillNode: StorageNode? {
        breadcrumbStack.last ?? storageScanResult?.root
    }

    var totalSelectedCleanupBytes: UInt64 {
        cleanupGroups
            .filter(\.isActionableTrash)
            .reduce(UInt64(0)) { $0 &+ $1.selectedBytes }
    }

    var totalSelectedCleanupItems: [CleanupItem] {
        cleanupGroups
            .filter(\.isActionableTrash)
            .flatMap { $0.items.filter(\.isSelected) }
    }

    var cleanupBasketTotalBytes: UInt64 {
        cleanupBasket.reduce(UInt64(0)) { $0 &+ $1.sizeBytes }
    }

    var selectedInspectedApp: InstalledAppFootprint? {
        if let id = selectedAppID, let found = installedApps.first(where: { $0.id == id }) {
            return found
        }
        return installedApps.first
    }

    var actionBadgeCounts: [MedicSection: Int] {
        var counts: [MedicSection: Int] = [:]
        let criticalOrWarnRx = checkupReport.prescriptions.filter { $0.severity >= .warning }.count
        if criticalOrWarnRx > 0 { counts[.checkup] = criticalOrWarnRx }

        let actionableJunk = cleanupGroups.filter(\.isActionableTrash).flatMap(\.items).count
        if actionableJunk > 0 && cleanupGroups.filter(\.isActionableTrash).reduce(0, { $0 &+ $1.totalBytes }) >= 500_000_000 {
            counts[.cleanup] = actionableJunk
        }

        if !orphanedLeftovers.isEmpty {
            counts[.applications] = orphanedLeftovers.count
        }

        let brokenAgents = launchAgents.filter(\.isBrokenTarget).count
        if brokenAgents > 0 {
            counts[.startup] = brokenAgents
        }

        let runaway = processes.filter { $0.impact == .critical }.count
        if runaway > 0 {
            counts[.processes] = runaway
        }

        return counts
    }

    func startLiveTelemetry() {
        telemetryTask?.cancel()
        telemetryTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                await self.pollLiveTelemetryAsync()
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }

    func pollLiveTelemetry() {
        Task { [weak self] in
            await self?.pollLiveTelemetryAsync()
        }
    }

    func pollLiveTelemetryAsync() async {
        guard !isPollingTelemetry else { return }
        isPollingTelemetry = true
        defer { isPollingTelemetry = false }

        tickCounter += 1
        let runningMap = buildRunningAppsMap()
        let includePorts = (tickCounter == 1 || tickCounter % 3 == 0 || selectedSection == .hardwareNetwork)
        let previousPorts = self.network.listeningPorts

        let vSvc = vitalsService
        let bSvc = batteryService
        let pSvc = processService
        let nSvc = networkService

        let sampled = await Task.detached(priority: .utility) {
            let vitals = vSvc.sample()
            let battery = bSvc.sample()
            let procs = pSvc.sampleProcesses(runningApps: runningMap)
            var net = nSvc.sample(includePorts: includePorts)
            if !includePorts {
                net.listeningPorts = previousPorts
            }
            return (vitals, battery, procs, net)
        }.value

        self.vitals = sampled.0
        self.battery = sampled.1
        self.processes = sampled.2
        self.network = sampled.3

        // Prune exited PIDs from batch-quit selection so counts stay accurate
        if !selectedProcessPIDsForBatchQuit.isEmpty {
            let livePIDs = Set(sampled.2.map(\.pid))
            selectedProcessPIDsForBatchQuit = selectedProcessPIDsForBatchQuit.intersection(livePIDs)
        }

        appendHistory(&cpuHistory, value: sampled.0.cpuTotalPercent)
        appendHistory(&memoryHistory, value: sampled.0.memory.activeUsedFraction * 100.0)
        appendHistory(&netDownHistory, value: sampled.3.downloadBytesPerSec)
        appendHistory(&netUpHistory, value: sampled.3.uploadBytesPerSec)

        recomputeCheckupReport()
    }

    func runFullCheckup() async {
        isRunningFullCheckup = true
        await pollLiveTelemetryAsync()
        async let c: Void = scanJunkCleanup()
        async let a: Void = scanApplicationsAndOrphans()
        async let s: Void = scanStartupAgents()
        async let n: Void = runNetworkPing()
        _ = await (c, a, s, n)
        if storageScanResult == nil {
            startStorageScan(at: storageTargetURL)
        }
        recomputeCheckupReport()
        isRunningFullCheckup = false
    }

    func recomputeCheckupReport() {
        checkupReport = PrescriptionEngine.evaluate(
            vitals: vitals,
            battery: battery,
            processes: processes,
            cleanupGroups: cleanupGroups,
            orphans: orphanedLeftovers,
            launchAgents: launchAgents,
            installedApps: installedApps
        )
    }

    func startStorageScan(at url: URL) {
        storageTask?.cancel()
        storageTargetURL = url
        isScanningStorage = true
        storageProgress = StorageScanProgress(scannedFiles: 0, bytesTallied: 0, currentDirectory: url.lastPathComponent)

        storageTask = Task.detached(priority: .userInitiated) { [weak self] in
            guard let self else { return }
            let result = await self.storageService.scan(rootURL: url) { progress in
                Task { @MainActor in
                    self.storageProgress = progress
                }
            }
            if Task.isCancelled { return }
            await MainActor.run {
                self.storageScanResult = result
                self.breadcrumbStack = [result.root]
                self.selectedStorageNode = result.root.children.first
                self.hoveredStorageNode = nil
                self.isScanningStorage = false
                self.recomputeCheckupReport()
            }
        }
    }

    func drillIntoStorageNode(_ node: StorageNode) {
        guard node.isDirectory && !node.isPackage && !node.children.isEmpty else {
            selectedStorageNode = node
            return
        }
        if breadcrumbStack.last?.id != node.id {
            breadcrumbStack.append(node)
        }
        selectedStorageNode = node.children.first
        hoveredStorageNode = nil
    }

    func jumpToBreadcrumb(index: Int) {
        guard index >= 0 && index < breadcrumbStack.count else { return }
        breadcrumbStack = Array(breadcrumbStack.prefix(index + 1))
        selectedStorageNode = breadcrumbStack.last?.children.first
        hoveredStorageNode = nil
    }

    func stepUpStorageLevel() {
        if breadcrumbStack.count > 1 {
            breadcrumbStack.removeLast()
            selectedStorageNode = breadcrumbStack.last?.children.first
            hoveredStorageNode = nil
        }
    }

    func pickStorageFolderWithPanel() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Scan Folder"
        panel.message = "Choose a folder for Storage X-Ray analysis"
        if panel.runModal() == .OK, let url = panel.url {
            startStorageScan(at: url)
        }
    }

    func scanApplicationsAndOrphans() async {
        isScanningApps = true
        let svc = appService
        let (apps, orphans) = await Task.detached(priority: .userInitiated) {
            await svc.scanAppsAndOrphans()
        }.value
        self.installedApps = apps
        self.orphanedLeftovers = orphans
        self.selectedOrphanPaths = Set(orphans.map(\.id))
        self.selectedBatchAppIDs = self.selectedBatchAppIDs.intersection(Set(apps.map(\.id)))
        if let currentID = self.selectedAppID, let current = apps.first(where: { $0.id == currentID }) {
            self.selectAppForInspection(current)
        } else if let first = apps.first {
            self.selectAppForInspection(first)
        } else {
            self.selectedAppID = nil
            self.selectedUninstallFilePaths = []
        }
        self.isScanningApps = false
        self.recomputeCheckupReport()
    }

    func scanJunkCleanup() async {
        isScanningCleanup = true
        let svc = cleanupService
        let groups = await Task.detached(priority: .userInitiated) {
            await svc.scanSafeCleanupGroups()
        }.value
        self.cleanupGroups = groups
        self.isScanningCleanup = false
        self.recomputeCheckupReport()
    }

    func scanStartupAgents() async {
        isScanningStartup = true
        var runningSet: Set<String> = []
        for p in processes {
            runningSet.insert(p.name.lowercased())
            if !p.executablePath.isEmpty {
                runningSet.insert(p.executablePath.lowercased())
                runningSet.insert(URL(fileURLWithPath: p.executablePath).lastPathComponent.lowercased())
            }
        }
        let svc = startupService
        let items = await Task.detached(priority: .userInitiated) {
            svc.scanLaunchAgents(runningProcessNamesAndPaths: runningSet)
        }.value
        self.launchAgents = items
        self.isScanningStartup = false
        self.recomputeCheckupReport()
    }

    func runNetworkPing() async {
        isPingingNetwork = true
        let svc = networkService
        let result = await svc.runConnectivityPulse()
        self.network.isOnline = result.online
        self.network.dnsLatencyMs = result.dnsMs
        self.network.httpsLatencyMs = result.httpsMs
        self.isPingingNetwork = false
    }

    // MARK: - Safe Actions

    func revealInFinder(_ url: URL) {
        remediationService.revealInFinder([url])
    }

    func openTrashInFinder() {
        let trashURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")
        NSWorkspace.shared.open(trashURL)
    }

    // MARK: - App Uninstaller Actions

    func selectAppForInspection(_ app: InstalledAppFootprint) {
        selectedAppID = app.id
        if !app.associatedFiles.isEmpty {
            selectedUninstallFilePaths = Set(app.associatedFiles.map(\.url.path))
        } else {
            var paths: Set<String> = [app.bundleURL.path]
            for url in app.relatedPaths { paths.insert(url.path) }
            for url in app.cachePaths { paths.insert(url.path) }
            selectedUninstallFilePaths = paths
        }
    }

    func toggleUninstallFileSelection(_ path: String) {
        if selectedUninstallFilePaths.contains(path) {
            selectedUninstallFilePaths.remove(path)
        } else {
            selectedUninstallFilePaths.insert(path)
        }
    }

    func promptCompleteUninstall(for app: InstalledAppFootprint) {
        if app.isAppleSystemApp || !SafeRemediationService.isSafeToTrash(app.bundleURL) {
            showToast("\(app.name) is protected and cannot be uninstalled.", isError: true)
            return
        }

        let files: [AssociatedAppFile]
        if !app.associatedFiles.isEmpty {
            if selectedAppID == app.id && !selectedUninstallFilePaths.isEmpty {
                files = app.associatedFiles.filter { selectedUninstallFilePaths.contains($0.url.path) }
            } else {
                files = app.associatedFiles
            }
        } else {
            var fallback: [AssociatedAppFile] = [
                AssociatedAppFile(url: app.bundleURL, kind: .appBundle, sizeBytes: app.appBundleBytes)
            ]
            for url in app.relatedPaths {
                fallback.append(AssociatedAppFile(url: url, kind: .supportData, sizeBytes: SafeRemediationService.allocatedSize(of: url)))
            }
            for url in app.cachePaths {
                fallback.append(AssociatedAppFile(url: url, kind: .cachesAndLogs, sizeBytes: SafeRemediationService.allocatedSize(of: url)))
            }
            files = fallback
        }

        guard !files.isEmpty else {
            showToast("Select at least one file to remove for \(app.name).", isError: true)
            return
        }

        let urls = files.map(\.url)
        var sizes: [URL: UInt64] = [:]
        for file in files {
            sizes[file.url] = file.sizeBytes
        }

        let isRunning = !app.bundleIdentifier.isEmpty
            && NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleIdentifier).contains {
                SafeRemediationService.matchesTargetBundleURL(runningBundleURL: $0.bundleURL, targetBundleURL: app.bundleURL)
            }
        let runningNote = isRunning ? " Mac Medic will quit \(app.name) first, then move" : " Moves"

        requestTrash(
            title: "Uninstall \(app.name)?",
            explanation: "\(runningNote) \(files.count) associated item\(files.count == 1 ? "" : "s") (app bundle, settings, and support data) to macOS Trash — reversible anytime in Finder.",
            urls: urls,
            estimatedSizes: sizes,
            appsToQuit: app.bundleIdentifier.isEmpty ? [] : [QuitAppTarget(bundleIdentifier: app.bundleIdentifier, bundleURL: app.bundleURL)]
        ) { [weak self] in
            guard let self else { return }
            self.selectedBatchAppIDs.remove(app.id)
            if self.selectedAppID == app.id {
                self.selectedAppID = nil
            }
            Task { await self.scanApplicationsAndOrphans() }
        }
    }

    func promptBatchUninstallSelectedApps() {
        let targets = installedApps.filter {
            selectedBatchAppIDs.contains($0.id)
                && !$0.isAppleSystemApp
                && SafeRemediationService.isSafeToTrash($0.bundleURL)
        }
        guard !targets.isEmpty else {
            showToast("Select one or more third-party apps to uninstall.", isError: true)
            return
        }

        var urls: [URL] = []
        var seen: Set<String> = []
        var sizes: [URL: UInt64] = [:]
        var appsToQuit: [QuitAppTarget] = []

        for app in targets {
            if !app.bundleIdentifier.isEmpty {
                appsToQuit.append(QuitAppTarget(bundleIdentifier: app.bundleIdentifier, bundleURL: app.bundleURL))
            }
            let files = app.associatedFiles.isEmpty
                ? [AssociatedAppFile(url: app.bundleURL, kind: .appBundle, sizeBytes: app.appBundleBytes)]
                : app.associatedFiles
            for file in files {
                if seen.insert(file.url.path).inserted {
                    urls.append(file.url)
                    sizes[file.url] = file.sizeBytes
                }
            }
        }

        let namesSummary = targets.prefix(3).map(\.name).joined(separator: ", ")
            + (targets.count > 3 ? " and \(targets.count - 3) more" : "")

        requestTrash(
            title: "Uninstall \(targets.count) App\(targets.count == 1 ? "" : "s")?",
            explanation: "Quits any running instances and moves \(namesSummary) along with all associated data and caches (\(urls.count) items) to macOS Trash.",
            urls: urls,
            estimatedSizes: sizes,
            appsToQuit: appsToQuit
        ) { [weak self] in
            guard let self else { return }
            self.selectedBatchAppIDs.removeAll()
            self.selectedAppID = nil
            Task { await self.scanApplicationsAndOrphans() }
        }
    }

    func promptResetApp(_ app: InstalledAppFootprint) {
        if app.isAppleSystemApp || !SafeRemediationService.isSafeToTrash(app.bundleURL) {
            showToast("\(app.name) is protected and cannot be reset.", isError: true)
            return
        }

        let nonBundleFiles: [AssociatedAppFile]
        if !app.associatedFiles.isEmpty {
            nonBundleFiles = app.associatedFiles.filter { $0.kind != .appBundle }
        } else {
            nonBundleFiles = (app.relatedPaths.map { AssociatedAppFile(url: $0, kind: .supportData, sizeBytes: SafeRemediationService.allocatedSize(of: $0)) })
                + (app.cachePaths.map { AssociatedAppFile(url: $0, kind: .cachesAndLogs, sizeBytes: SafeRemediationService.allocatedSize(of: $0)) })
        }

        guard !nonBundleFiles.isEmpty else {
            showToast("No settings, containers, or caches found to reset for \(app.name).", isError: false)
            return
        }

        let urls = nonBundleFiles.map(\.url)
        var sizes: [URL: UInt64] = [:]
        for file in nonBundleFiles {
            sizes[file.url] = file.sizeBytes
        }

        requestTrash(
            title: "Reset \(app.name) to Fresh State?",
            explanation: "Keeps \(app.name) installed in Applications while moving its preferences, app data, and caches (\(nonBundleFiles.count) items) to Trash so it launches like new.",
            urls: urls,
            estimatedSizes: sizes,
            appsToQuit: app.bundleIdentifier.isEmpty ? [] : [QuitAppTarget(bundleIdentifier: app.bundleIdentifier, bundleURL: app.bundleURL)]
        ) { [weak self] in
            Task { await self?.scanApplicationsAndOrphans() }
        }
    }

    func promptClearAppCache(_ app: InstalledAppFootprint) {
        if app.isAppleSystemApp || !SafeRemediationService.isSafeToTrash(app.bundleURL) {
            showToast("\(app.name) is protected and its caches cannot be cleared.", isError: true)
            return
        }

        let cacheFiles: [AssociatedAppFile]
        if !app.associatedFiles.isEmpty {
            cacheFiles = app.associatedFiles.filter { $0.kind == .cachesAndLogs }
        } else {
            cacheFiles = app.cachePaths.map {
                AssociatedAppFile(url: $0, kind: .cachesAndLogs, sizeBytes: SafeRemediationService.allocatedSize(of: $0))
            }
        }

        guard !cacheFiles.isEmpty else {
            showToast("No regenerable caches or logs found for \(app.name).", isError: false)
            return
        }

        let urls = cacheFiles.map(\.url)
        var sizes: [URL: UInt64] = [:]
        for file in cacheFiles {
            sizes[file.url] = file.sizeBytes
        }

        requestTrash(
            title: "Clear \(app.name) Caches & Logs?",
            explanation: "Clears regenerable cache and log folders for \(app.name) while keeping the app and your settings untouched.",
            urls: urls,
            estimatedSizes: sizes
        ) { [weak self] in
            Task { await self?.scanApplicationsAndOrphans() }
        }
    }

    // MARK: - Storage Cleanup Basket

    func isInCleanupBasket(_ node: StorageNode) -> Bool {
        cleanupBasket.contains { $0.id == node.id || $0.url.path == node.url.path }
    }

    func toggleCleanupBasket(_ node: StorageNode) {
        if let idx = cleanupBasket.firstIndex(where: { $0.id == node.id || $0.url.path == node.url.path }) {
            cleanupBasket.remove(at: idx)
            return
        }
        guard SafeRemediationService.isSafeToTrash(node.url) else {
            showToast("Protected macOS system locations cannot be added to the Cleanup Basket.", isError: true)
            return
        }
        cleanupBasket.append(node)
    }

    func clearCleanupBasket() {
        cleanupBasket.removeAll()
    }

    func promptTrashCleanupBasket() {
        guard !cleanupBasket.isEmpty else {
            showToast("Your Cleanup Basket is empty.", isError: false)
            return
        }
        let items = cleanupBasket
        let urls = items.map(\.url)
        var sizes: [URL: UInt64] = [:]
        for item in items {
            sizes[item.url] = item.sizeBytes
        }
        requestTrash(
            title: "Move Cleanup Basket to Trash?",
            explanation: "Moves \(items.count) collected item\(items.count == 1 ? "" : "s") (\(ByteFormatterHelper.formatBytes(cleanupBasketTotalBytes))) to macOS Trash — reversible anytime in Finder.",
            urls: urls,
            estimatedSizes: sizes
        ) { [weak self] in
            guard let self else { return }
            self.cleanupBasket.removeAll()
            self.startStorageScan(at: self.storageTargetURL)
        }
    }

    // MARK: - Speed, Batch Quit & 1-Click Maintenance

    func promptBatchQuitProcesses(_ records: [ProcessRecord]) {
        let eligible = records.filter { !$0.isProtectedSystemProcess }
        guard !eligible.isEmpty else {
            showToast("Select one or more non-system apps to quit.", isError: true)
            return
        }

        if eligible.count == 1, let single = eligible.first {
            pendingProcessAction = PendingProcessConfirmation(process: single, force: false)
            return
        }

        let totalMem = eligible.reduce(UInt64(0)) { $0 &+ $1.residentBytes }
        let names = eligible.prefix(4).map(\.name).joined(separator: ", ")
            + (eligible.count > 4 ? " and \(eligible.count - 4) more" : "")

        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "Quit \(eligible.count) Selected Apps?"
        alert.informativeText = "Mac Medic will gracefully close \(names) to free roughly \(ByteFormatterHelper.formatMemory(totalMem)) of memory. Open apps will prompt you if you have unsaved changes."
        alert.addButton(withTitle: "Quit \(eligible.count) Apps")
        alert.addButton(withTitle: "Keep Running")

        guard alert.runModal() == .alertFirstButtonReturn else { return }

        var quitCount = 0
        for rec in eligible {
            if case .success = processService.quitProcess(rec, force: false) {
                quitCount += 1
            }
        }
        selectedProcessPIDsForBatchQuit.removeAll()

        if quitCount > 0 {
            showToast("Sent graceful quit to \(quitCount) app\(quitCount == 1 ? "" : "s") — freeing ~\(ByteFormatterHelper.formatMemory(totalMem)).", isError: false)
            Task {
                try? await Task.sleep(nanoseconds: 700_000_000)
                self.pollLiveTelemetry()
            }
        } else {
            showToast("Could not quit the selected processes.", isError: true)
        }
    }

    func promptSmartCareQuickFix() {
        let cleanupItems = totalSelectedCleanupItems
        let brokenUserAgents = launchAgents.filter { $0.isBrokenTarget && $0.scope == .userAgent }

        var urls: [URL] = []
        var sizes: [URL: UInt64] = [:]
        var seen: Set<String> = []

        for item in cleanupItems {
            if seen.insert(item.url.path).inserted {
                urls.append(item.url)
                sizes[item.url] = item.sizeBytes
            }
        }
        for agent in brokenUserAgents {
            if seen.insert(agent.plistURL.path).inserted {
                urls.append(agent.plistURL)
                sizes[agent.plistURL] = max(4096, SafeRemediationService.allocatedSize(of: agent.plistURL))
            }
        }

        guard !urls.isEmpty else {
            showToast("Everything looks spotless — no quick-fix junk or broken login items found.", isError: false)
            return
        }

        var parts: [String] = []
        if !cleanupItems.isEmpty {
            parts.append("\(cleanupItems.count) safe cleanup item\(cleanupItems.count == 1 ? "" : "s")")
        }
        if !brokenUserAgents.isEmpty {
            parts.append("\(brokenUserAgents.count) broken login item\(brokenUserAgents.count == 1 ? "" : "s")")
        }

        requestTrash(
            title: "Run Smart Care Quick Fix?",
            explanation: "Safely moves \(parts.joined(separator: " and ")) to macOS Trash — completely reversible in Finder.",
            urls: urls,
            estimatedSizes: sizes
        ) { [weak self] in
            Task {
                await self?.scanJunkCleanup()
                await self?.scanStartupAgents()
            }
        }
    }

    func flushDNSCacheAction() {
        Task {
            let success = await Task.detached(priority: .userInitiated) { () -> Bool in
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/dscacheutil")
                proc.arguments = ["-flushcache"]
                do {
                    try proc.run()
                    proc.waitUntilExit()
                    return proc.terminationStatus == 0
                } catch {
                    return false
                }
            }.value
            if success {
                showToast("DNS cache flushed — network lookups refreshed.", isError: false)
            } else {
                showToast("Could not flush DNS cache on this macOS session.", isError: true)
            }
        }
    }

    func resetQuickLookCacheAction() {
        Task {
            let success = await Task.detached(priority: .userInitiated) { () -> Bool in
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/qlmanage")
                proc.arguments = ["-r", "cache"]
                proc.standardOutput = Pipe()
                proc.standardError = Pipe()
                do {
                    try proc.run()
                    proc.waitUntilExit()
                    return proc.terminationStatus == 0
                } catch {
                    return false
                }
            }.value
            if success {
                showToast("QuickLook thumbnail cache reset — Finder previews refreshed.", isError: false)
            } else {
                showToast("Could not reset QuickLook thumbnail cache.", isError: true)
            }
        }
    }

    func requestTrash(
        title: String,
        explanation: String,
        urls: [URL],
        estimatedSizes: [URL: UInt64],
        appsToQuit: [QuitAppTarget] = [],
        onComplete: @escaping () -> Void = {}
    ) {
        let safeURLs = urls.filter { SafeRemediationService.isSafeToTrash($0) }
        guard !safeURLs.isEmpty else {
            showToast("Protected macOS system locations cannot be moved to Trash.", isError: true)
            return
        }
        let total = safeURLs.reduce(UInt64(0)) { $0 &+ (estimatedSizes[$1] ?? 0) }
        pendingTrash = PendingTrashConfirmation(
            title: title,
            explanation: explanation,
            urls: safeURLs,
            estimatedSizes: estimatedSizes,
            totalBytes: total,
            appsToQuit: appsToQuit,
            onComplete: onComplete
        )
    }

    func executePendingTrash() {
        guard let req = pendingTrash else { return }
        pendingTrash = nil

        let myPID = ProcessInfo.processInfo.processIdentifier
        let targets = req.appsToQuit.filter { !$0.bundleIdentifier.isEmpty }
        var terminatedAny = false
        for target in targets {
            let running = NSRunningApplication.runningApplications(withBundleIdentifier: target.bundleIdentifier)
            for app in running where app.processIdentifier != myPID {
                guard SafeRemediationService.matchesTargetBundleURL(
                    runningBundleURL: app.bundleURL,
                    targetBundleURL: target.bundleURL
                ) else {
                    continue
                }
                app.terminate()
                terminatedAny = true
            }
        }

        Task { [weak self] in
            guard let self else { return }
            if terminatedAny {
                // Poll up to 1.8s so heavier apps finish exiting cleanly before trashing
                for _ in 0..<12 {
                    try? await Task.sleep(nanoseconds: 150_000_000)
                    let stillRunning = targets.contains { target in
                        NSRunningApplication.runningApplications(withBundleIdentifier: target.bundleIdentifier)
                            .contains { running in
                                running.processIdentifier != myPID
                                    && !running.isTerminated
                                    && SafeRemediationService.matchesTargetBundleURL(
                                        runningBundleURL: running.bundleURL,
                                        targetBundleURL: target.bundleURL
                                    )
                            }
                    }
                    if !stillRunning { break }
                }
            }
            await self.performTrashOperationAsync(req)
        }
    }

    private func performTrashOperationAsync(_ req: PendingTrashConfirmation) async {
        let svc = remediationService
        let urls = req.urls
        let sizes = req.estimatedSizes
        let result = await Task.detached(priority: .userInitiated) {
            svc.moveItemsToTrash(urls, estimatedSizes: sizes)
        }.value

        if result.trashedCount > 0 {
            showToast("Moved \(result.trashedCount) item\(result.trashedCount == 1 ? "" : "s") (\(ByteFormatterHelper.formatBytes(result.reclaimedBytes))) to Trash — reversible in Finder.", isError: false)
            req.onComplete()
            await pollLiveTelemetryAsync()
        } else if !result.errors.isEmpty {
            showToast(result.errors.first ?? "Could not move items to Trash.", isError: true)
        } else {
            showToast("No eligible items were moved to Trash.", isError: true)
        }
    }

    func executePendingProcessAction() {
        guard let req = pendingProcessAction else { return }
        pendingProcessAction = nil
        let result = processService.quitProcess(req.process, force: req.force)
        switch result {
        case .success(let msg):
            showToast(msg, isError: false)
            Task {
                try? await Task.sleep(nanoseconds: 600_000_000)
                self.pollLiveTelemetry()
            }
        case .failure(let err):
            showToast(err.localizedDescription, isError: true)
        }
    }

    func toggleLaunchAgent(_ item: LaunchAgentItem) {
        do {
            _ = try startupService.setUserAgentEnabled(item, enabled: !item.isEnabled)
            let verb = item.isEnabled ? "Disabled" : "Re-enabled"
            showToast("\(verb) \(item.vendorName) login agent (\(item.label)).", isError: false)
            Task { await scanStartupAgents() }
        } catch {
            showToast(error.localizedDescription, isError: true)
        }
    }

    func toggleCleanupItem(groupKind: CleanupGroupKind, itemID: String) {
        guard let gIdx = cleanupGroups.firstIndex(where: { $0.kind == groupKind }),
              let iIdx = cleanupGroups[gIdx].items.firstIndex(where: { $0.id == itemID }) else { return }
        cleanupGroups[gIdx].items[iIdx].isSelected.toggle()
    }

    func setCleanupGroupSelection(groupKind: CleanupGroupKind, selected: Bool) {
        guard let gIdx = cleanupGroups.firstIndex(where: { $0.kind == groupKind }) else { return }
        for i in cleanupGroups[gIdx].items.indices {
            cleanupGroups[gIdx].items[i].isSelected = selected
        }
    }

    func showToast(_ message: String, isError: Bool) {
        toastMessage = message
        toastIsError = isError
        Task {
            try? await Task.sleep(nanoseconds: 4_500_000_000)
            if self.toastMessage == message {
                self.toastMessage = nil
            }
        }
    }

    private func buildRunningAppsMap() -> [Int32: ProcessMonitorService.RunningAppInfo] {
        var map: [Int32: ProcessMonitorService.RunningAppInfo] = [:]
        for app in NSWorkspace.shared.runningApplications {
            map[app.processIdentifier] = ProcessMonitorService.RunningAppInfo(
                localizedName: app.localizedName,
                bundleIdentifier: app.bundleIdentifier,
                isRegularGUI: app.activationPolicy == .regular
            )
        }
        return map
    }

    private func appendHistory(_ array: inout [Double], value: Double) {
        array.append(value)
        if array.count > 40 {
            array.removeFirst(array.count - 40)
        }
    }

    // MARK: - Rich Snapshot Preview Seeder (for --render-snapshots verification)

    static func makeSnapshotPreviewStore(sanitizedForPublicDocs: Bool = true) -> MedicStore {
        let store = MedicStore(autoStart: false)

        // Seed live Darwin vitals (or clean Apple M4 showcase vitals when generating public screenshots)
        if sanitizedForPublicDocs {
            store.vitals = SystemVitalsSnapshot(
                timestamp: Date(),
                chipBrand: "Apple M4",
                totalCores: 10,
                pCoreCount: 4,
                eCoreCount: 6,
                cpuTotalPercent: 24.6,
                cpuSystemPercent: 6.4,
                cpuUserPercent: 18.2,
                pCoreUsagePercent: 31.4,
                eCoreUsagePercent: 19.8,
                perCoreUsage: [18, 22, 16, 21, 19, 23, 34, 29, 32, 31],
                memory: MemoryBreakdown(
                    totalBytes: 17_179_869_184,
                    appBytes: 5_400_000_000,
                    wiredBytes: 2_650_000_000,
                    compressedBytes: 1_920_000_000,
                    cachedFilesBytes: 4_380_000_000,
                    freeBytes: 2_829_869_184,
                    swapUsedBytes: 1_840_000_000,
                    swapTotalBytes: 3_221_225_472,
                    pressureLevel: .normal
                ),
                storage: StorageVolumeMetrics(
                    totalBytes: 245_107_195_904,
                    usedBytes: 211_400_000_000,
                    purgeableBytes: 12_800_000_000,
                    strictFreeBytes: 20_907_195_904
                ),
                thermalState: .nominal,
                uptimeSeconds: 3 * 86400 + 6 * 3600 + 25 * 60
            )
        } else {
            let liveVitals = store.vitalsService.sample()
            var vitals = liveVitals
            if vitals.cpuTotalPercent < 1.0 {
                vitals.cpuTotalPercent = 24.6
                vitals.cpuUserPercent = 18.2
                vitals.cpuSystemPercent = 6.4
                vitals.pCoreUsagePercent = 31.4
                vitals.eCoreUsagePercent = 19.8
                vitals.perCoreUsage = [18, 22, 16, 21, 19, 23, 34, 29, 32, 31]
            }
            store.vitals = vitals
        }
        store.cpuHistory = [16, 18, 21, 25, 22, 19, 28, 34, 31, 26, 23, 25, 29, 27, 24, 22, 26, 30, 28, 24, 21, 25, 27, 23, 24, 26, 22, 25, 24, 25]
        store.memoryHistory = [71, 72, 72, 73, 74, 73, 75, 76, 75, 74, 74, 75, 76, 77, 76, 75, 75, 76, 76, 77, 76, 75, 76, 77, 76, 76, 77, 76, 76, 76]
        store.netDownHistory = [120_000, 480_000, 1_450_000, 3_200_000, 2_100_000, 890_000, 620_000, 1_900_000, 4_100_000, 2_800_000, 1_300_000, 950_000, 740_000, 1_600_000, 2_400_000]
        store.netUpHistory = [45_000, 90_000, 210_000, 340_000, 180_000, 110_000, 95_000, 260_000, 410_000, 290_000, 140_000, 120_000, 95_000, 190_000, 230_000]

        // Battery (use live if unrestricted, else realistic M4 MacBook Air snapshot)
        let liveBatt = store.batteryService.sample()
        if liveBatt.isPresent && !liveBatt.isTelemetryRestricted {
            store.battery = liveBatt
        } else {
            store.battery = BatteryVitals(
                isPresent: true,
                isTelemetryRestricted: false,
                chargePercent: 78,
                healthPercent: 97.4,
                cycleCount: 64,
                designCapacitymAh: 4558,
                currentMaxCapacitymAh: 4439,
                voltageMillivolts: 11840,
                amperageMilliamps: -610,
                wattage: -7.22,
                temperatureCelsius: 30.4,
                isCharging: false,
                isPluggedIn: false,
                timeRemainingMinutes: 495,
                condition: "Normal"
            )
        }

        // Processes (clean showcase list for public docs, or live Darwin processes)
        let liveProcs = sanitizedForPublicDocs ? [] : store.processService.sampleProcesses(runningApps: store.buildRunningAppsMap())
        if liveProcs.count >= 8 {
            store.processes = liveProcs
        } else {
            store.processes = [
                ProcessRecord(pid: 412, ppid: 1, name: "Google Chrome", executablePath: "/Applications/Google Chrome.app", isGUIApp: true, cpuPercent: 28.4, residentBytes: 1_940_000_000, threadCount: 38, uid: 501, impact: .warning),
                ProcessRecord(pid: 518, ppid: 1, name: "Docker Desktop", executablePath: "/Applications/Docker.app", isGUIApp: true, cpuPercent: 14.2, residentBytes: 1_420_000_000, threadCount: 44, uid: 501, impact: .warning),
                ProcessRecord(pid: 804, ppid: 1, name: "Xcode", executablePath: "/Applications/Xcode.app", isGUIApp: true, cpuPercent: 9.8, residentBytes: 980_000_000, threadCount: 29, uid: 501, impact: .advisory),
                ProcessRecord(pid: 291, ppid: 1, name: "WindowServer", executablePath: "/System/Library/PrivateFrameworks/SkyLight.framework/Resources/WindowServer", isGUIApp: false, cpuPercent: 7.1, residentBytes: 640_000_000, threadCount: 19, uid: 88, impact: .advisory, isProtectedSystemProcess: true),
                ProcessRecord(pid: 932, ppid: 1, name: "Slack", executablePath: "/Applications/Slack.app", isGUIApp: true, cpuPercent: 3.4, residentBytes: 512_000_000, threadCount: 22, uid: 501, impact: .healthy),
                ProcessRecord(pid: 1102, ppid: 1, name: "node (vite dev)", executablePath: "/opt/homebrew/bin/node", isGUIApp: false, cpuPercent: 1.8, residentBytes: 245_000_000, threadCount: 11, uid: 501, impact: .healthy)
            ]
        }
        store.selectedProcessPID = store.processes.first?.pid

        // Network & Listening Ports
        var net = sanitizedForPublicDocs ? NetworkSnapshot(primaryIP: "192.168.1.42") : store.networkService.sample(includePorts: true)
        net.downloadBytesPerSec = max(net.downloadBytesPerSec, 2_420_000)
        net.uploadBytesPerSec = max(net.uploadBytesPerSec, 235_000)
        net.dnsLatencyMs = 11.4
        net.httpsLatencyMs = 34.8
        net.isOnline = true
        if net.listeningPorts.isEmpty {
            net.listeningPorts = [
                ListeningPortItem(port: 3000, bindAddress: "127.0.0.1", isExposedExternally: false, pid: 1102, processName: "node", executablePath: "/opt/homebrew/bin/node"),
                ListeningPortItem(port: 5173, bindAddress: "0.0.0.0", isExposedExternally: true, pid: 1148, processName: "vite", executablePath: "/opt/homebrew/bin/node"),
                ListeningPortItem(port: 5432, bindAddress: "127.0.0.1", isExposedExternally: false, pid: 1209, processName: "postgres", executablePath: "/opt/homebrew/opt/postgresql/bin/postgres"),
                ListeningPortItem(port: 11434, bindAddress: "127.0.0.1", isExposedExternally: false, pid: 1344, processName: "ollama", executablePath: "/opt/homebrew/bin/ollama")
            ]
        }
        store.network = net

        // Rich multi-level Storage X-Ray tree (privacy-safe demo home path)
        let home = URL(fileURLWithPath: "/Users/alex")
        let libCaches = StorageNode(
            url: home.appendingPathComponent("Library/Caches"),
            name: "Caches",
            sizeBytes: 28_400_000_000,
            isDirectory: true,
            category: .developerAndCaches,
            fileCount: 42180,
            children: [
                StorageNode(url: home.appendingPathComponent("Library/Caches/Homebrew"), name: "Homebrew", sizeBytes: 9_800_000_000, isDirectory: true, category: .developerAndCaches, fileCount: 1420),
                StorageNode(url: home.appendingPathComponent("Library/Caches/Google"), name: "Google Chrome", sizeBytes: 7_100_000_000, isDirectory: true, category: .developerAndCaches, fileCount: 18400),
                StorageNode(url: home.appendingPathComponent("Library/Caches/com.spotify.client"), name: "Spotify Cache", sizeBytes: 6_300_000_000, isDirectory: true, category: .developerAndCaches, fileCount: 9210),
                StorageNode(url: home.appendingPathComponent("Library/Caches/pip"), name: "pip", sizeBytes: 5_200_000_000, isDirectory: true, category: .developerAndCaches, fileCount: 4120)
            ]
        )
        let libSupport = StorageNode(
            url: home.appendingPathComponent("Library/Application Support"),
            name: "Application Support",
            sizeBytes: 34_600_000_000,
            isDirectory: true,
            category: .containersAndData,
            fileCount: 68120,
            children: [
                StorageNode(url: home.appendingPathComponent("Library/Application Support/Docker"), name: "Docker VM", sizeBytes: 18_400_000_000, isDirectory: true, category: .containersAndData, fileCount: 145),
                StorageNode(url: home.appendingPathComponent("Library/Application Support/Google"), name: "Google", sizeBytes: 8_900_000_000, isDirectory: true, category: .containersAndData, fileCount: 22100),
                StorageNode(url: home.appendingPathComponent("Library/Application Support/Slack"), name: "Slack", sizeBytes: 7_300_000_000, isDirectory: true, category: .containersAndData, fileCount: 14800)
            ]
        )
        let libDev = StorageNode(
            url: home.appendingPathComponent("Library/Developer"),
            name: "Developer",
            sizeBytes: 24_200_000_000,
            isDirectory: true,
            category: .developerAndCaches,
            fileCount: 31400,
            children: [
                StorageNode(url: home.appendingPathComponent("Library/Developer/Xcode/DerivedData"), name: "DerivedData", sizeBytes: 14_800_000_000, isDirectory: true, category: .developerAndCaches, fileCount: 19200),
                StorageNode(url: home.appendingPathComponent("Library/Developer/CoreSimulator"), name: "CoreSimulator", sizeBytes: 9_400_000_000, isDirectory: true, category: .developerAndCaches, fileCount: 12200)
            ]
        )
        let libraryNode = StorageNode(
            url: home.appendingPathComponent("Library"),
            name: "Library",
            sizeBytes: 87_200_000_000,
            isDirectory: true,
            category: .containersAndData,
            fileCount: 141700,
            children: [libSupport, libCaches, libDev]
        )
        let appsNode = StorageNode(
            url: URL(fileURLWithPath: "/Applications"),
            name: "Applications",
            sizeBytes: 42_600_000_000,
            isDirectory: true,
            category: .applications,
            fileCount: 48,
            children: [
                StorageNode(url: URL(fileURLWithPath: "/Applications/Xcode.app"), name: "Xcode.app", sizeBytes: 15_400_000_000, isDirectory: true, isPackage: true, category: .applications),
                StorageNode(url: URL(fileURLWithPath: "/Applications/Docker.app"), name: "Docker.app", sizeBytes: 6_200_000_000, isDirectory: true, isPackage: true, category: .applications),
                StorageNode(url: URL(fileURLWithPath: "/Applications/Final Cut Pro.app"), name: "Final Cut Pro.app", sizeBytes: 5_800_000_000, isDirectory: true, isPackage: true, category: .applications),
                StorageNode(url: URL(fileURLWithPath: "/Applications/Google Chrome.app"), name: "Google Chrome.app", sizeBytes: 2_400_000_000, isDirectory: true, isPackage: true, category: .applications),
                StorageNode(url: URL(fileURLWithPath: "/Applications/Other Apps"), name: "Other Apps (34)", sizeBytes: 12_800_000_000, isDirectory: true, category: .applications, fileCount: 34)
            ]
        )
        let mediaNode = StorageNode(
            url: home.appendingPathComponent("Movies"),
            name: "Movies & Photos",
            sizeBytes: 26_800_000_000,
            isDirectory: true,
            category: .media,
            fileCount: 1840,
            children: [
                StorageNode(url: home.appendingPathComponent("Movies/4K_ScreenCapture_Demo.mov"), name: "4K_ScreenCapture_Demo.mov", sizeBytes: 11_400_000_000, isDirectory: false, category: .media),
                StorageNode(url: home.appendingPathComponent("Pictures/Photos Library.photoslibrary"), name: "Photos Library", sizeBytes: 15_400_000_000, isDirectory: true, isPackage: true, category: .media)
            ]
        )
        let downloadsNode = StorageNode(
            url: home.appendingPathComponent("Downloads"),
            name: "Downloads",
            sizeBytes: 16_900_000_000,
            isDirectory: true,
            category: .archivesAndInstallers,
            fileCount: 312,
            children: [
                StorageNode(url: home.appendingPathComponent("Downloads/macOS_SDK_Archive.xip"), name: "macOS_SDK_Archive.xip", sizeBytes: 6_800_000_000, isDirectory: false, category: .archivesAndInstallers),
                StorageNode(url: home.appendingPathComponent("Downloads/DockerDesktop-arm64.dmg"), name: "DockerDesktop-arm64.dmg", sizeBytes: 4_100_000_000, isDirectory: false, category: .archivesAndInstallers),
                StorageNode(url: home.appendingPathComponent("Downloads/DesignAssets_2025.zip"), name: "DesignAssets_2025.zip", sizeBytes: 3_600_000_000, isDirectory: false, category: .archivesAndInstallers),
                StorageNode(url: home.appendingPathComponent("Downloads/Ollama-Installer.dmg"), name: "Ollama-Installer.dmg", sizeBytes: 2_400_000_000, isDirectory: false, category: .archivesAndInstallers)
            ]
        )
        let docsNode = StorageNode(
            url: home.appendingPathComponent("Documents"),
            name: "Documents & Projects",
            sizeBytes: 18_500_000_000,
            isDirectory: true,
            category: .documentsAndCode,
            fileCount: 24910,
            children: [
                StorageNode(url: home.appendingPathComponent("Documents/Projects"), name: "Projects", sizeBytes: 13_900_000_000, isDirectory: true, category: .documentsAndCode, fileCount: 22100),
                StorageNode(url: home.appendingPathComponent("Documents/PDFs"), name: "Tax & Manuals", sizeBytes: 4_600_000_000, isDirectory: true, category: .documentsAndCode, fileCount: 2810)
            ]
        )

        let rootNode = StorageNode(
            url: home,
            name: "Home",
            sizeBytes: 192_000_000_000,
            isDirectory: true,
            category: .other,
            fileCount: 168810,
            children: [libraryNode, appsNode, mediaNode, docsNode, downloadsNode]
        )

        let now = Date()
        let largeFiles: [LargeFileItem] = [
            LargeFileItem(url: home.appendingPathComponent("Library/Application Support/Docker/Docker.raw"), name: "Docker.raw", sizeBytes: 18_400_000_000, category: .containersAndData, lastOpenedOrModified: now.addingTimeInterval(-3 * 86400), daysSinceTouched: 3, isStale: false, isInstaller: false),
            LargeFileItem(url: home.appendingPathComponent("Movies/4K_ScreenCapture_Demo.mov"), name: "4K_ScreenCapture_Demo.mov", sizeBytes: 11_400_000_000, category: .media, lastOpenedOrModified: now.addingTimeInterval(-142 * 86400), daysSinceTouched: 142, isStale: true, isInstaller: false),
            LargeFileItem(url: home.appendingPathComponent("Downloads/macOS_SDK_Archive.xip"), name: "macOS_SDK_Archive.xip", sizeBytes: 6_800_000_000, category: .archivesAndInstallers, lastOpenedOrModified: now.addingTimeInterval(-198 * 86400), daysSinceTouched: 198, isStale: true, isInstaller: true),
            LargeFileItem(url: home.appendingPathComponent("Downloads/DockerDesktop-arm64.dmg"), name: "DockerDesktop-arm64.dmg", sizeBytes: 4_100_000_000, category: .archivesAndInstallers, lastOpenedOrModified: now.addingTimeInterval(-116 * 86400), daysSinceTouched: 116, isStale: true, isInstaller: true),
            LargeFileItem(url: home.appendingPathComponent("Downloads/DesignAssets_2025.zip"), name: "DesignAssets_2025.zip", sizeBytes: 3_600_000_000, category: .archivesAndInstallers, lastOpenedOrModified: now.addingTimeInterval(-214 * 86400), daysSinceTouched: 214, isStale: true, isInstaller: false),
            LargeFileItem(url: home.appendingPathComponent("Downloads/Ollama-Installer.dmg"), name: "Ollama-Installer.dmg", sizeBytes: 2_400_000_000, category: .archivesAndInstallers, lastOpenedOrModified: now.addingTimeInterval(-64 * 86400), daysSinceTouched: 64, isStale: false, isInstaller: true)
        ]

        let catTallies: [CategoryTally] = [
            CategoryTally(category: .developerAndCaches, sizeBytes: 52_600_000_000, fileCount: 73580, topItems: [libDev, libCaches]),
            CategoryTally(category: .applications, sizeBytes: 42_600_000_000, fileCount: 48, topItems: Array(appsNode.children.prefix(3))),
            CategoryTally(category: .containersAndData, sizeBytes: 34_600_000_000, fileCount: 68120, topItems: libSupport.children),
            CategoryTally(category: .media, sizeBytes: 26_800_000_000, fileCount: 1840, topItems: mediaNode.children),
            CategoryTally(category: .documentsAndCode, sizeBytes: 18_500_000_000, fileCount: 24910, topItems: docsNode.children),
            CategoryTally(category: .archivesAndInstallers, sizeBytes: 16_900_000_000, fileCount: 312, topItems: downloadsNode.children)
        ]

        let extTallies: [ExtensionTally] = [
            ExtensionTally(ext: ".raw", sizeBytes: 18_400_000_000, fileCount: 2),
            ExtensionTally(ext: ".mov", sizeBytes: 14_200_000_000, fileCount: 19),
            ExtensionTally(ext: ".dmg", sizeBytes: 8_900_000_000, fileCount: 7),
            ExtensionTally(ext: ".xip", sizeBytes: 6_800_000_000, fileCount: 1),
            ExtensionTally(ext: ".zip", sizeBytes: 5_900_000_000, fileCount: 42),
            ExtensionTally(ext: ".sqlite", sizeBytes: 4_100_000_000, fileCount: 118),
            ExtensionTally(ext: ".asar", sizeBytes: 3_200_000_000, fileCount: 14),
            ExtensionTally(ext: ".pdf", sizeBytes: 2_800_000_000, fileCount: 311)
        ]

        store.storageScanResult = StorageScanResult(
            root: rootNode,
            largeFiles: largeFiles,
            categoryTallies: catTallies,
            extensionTallies: extTallies,
            totalScannedFiles: 168810,
            durationSeconds: 3.4
        )
        store.breadcrumbStack = [rootNode]
        store.selectedStorageNode = libraryNode

        // Seed 2 items in DaisyDisk-style Storage Cleanup Basket
        store.cleanupBasket = [
            StorageNode(
                url: home.appendingPathComponent("Downloads/macOS_SDK_Archive.xip"),
                name: "macOS_SDK_Archive.xip",
                sizeBytes: 6_800_000_000,
                isDirectory: false,
                category: .archivesAndInstallers
            ),
            StorageNode(
                url: home.appendingPathComponent("Downloads/DockerDesktop-arm64.dmg"),
                name: "DockerDesktop-arm64.dmg",
                sizeBytes: 4_100_000_000,
                isDirectory: false,
                category: .archivesAndInstallers
            )
        ]

        // Installed Apps with rich associatedFiles & lastOpenedDate for App Uninstaller Workbench
        let dockerFiles: [AssociatedAppFile] = [
            AssociatedAppFile(url: URL(fileURLWithPath: "/Applications/Docker.app"), kind: .appBundle, sizeBytes: 6_200_000_000),
            AssociatedAppFile(url: home.appendingPathComponent("Library/Containers/com.docker.docker"), kind: .supportData, sizeBytes: 16_800_000_000),
            AssociatedAppFile(url: home.appendingPathComponent("Library/Group Containers/group.com.docker"), kind: .supportData, sizeBytes: 1_560_000_000),
            AssociatedAppFile(url: home.appendingPathComponent("Library/Caches/com.docker.docker"), kind: .cachesAndLogs, sizeBytes: 980_000_000),
            AssociatedAppFile(url: home.appendingPathComponent("Library/Logs/Docker"), kind: .cachesAndLogs, sizeBytes: 220_000_000),
            AssociatedAppFile(url: home.appendingPathComponent("Library/Preferences/com.docker.docker.plist"), kind: .preferencesAndState, sizeBytes: 24_000),
            AssociatedAppFile(url: home.appendingPathComponent("Library/Saved Application State/com.docker.docker.savedState"), kind: .preferencesAndState, sizeBytes: 18_000),
            AssociatedAppFile(url: home.appendingPathComponent("Library/LaunchAgents/com.docker.helper.plist"), kind: .launchHelpers, sizeBytes: 8_000)
        ]
        let xcodeFiles: [AssociatedAppFile] = [
            AssociatedAppFile(url: URL(fileURLWithPath: "/Applications/Xcode.app"), kind: .appBundle, sizeBytes: 15_400_000_000),
            AssociatedAppFile(url: home.appendingPathComponent("Library/Application Support/Xcode"), kind: .supportData, sizeBytes: 3_080_000_000),
            AssociatedAppFile(url: home.appendingPathComponent("Library/Caches/com.apple.dt.Xcode"), kind: .cachesAndLogs, sizeBytes: 4_800_000_000),
            AssociatedAppFile(url: home.appendingPathComponent("Library/Preferences/com.apple.dt.Xcode.plist"), kind: .preferencesAndState, sizeBytes: 20_000)
        ]
        let chromeFiles: [AssociatedAppFile] = [
            AssociatedAppFile(url: URL(fileURLWithPath: "/Applications/Google Chrome.app"), kind: .appBundle, sizeBytes: 1_800_000_000),
            AssociatedAppFile(url: home.appendingPathComponent("Library/Application Support/Google/Chrome"), kind: .supportData, sizeBytes: 5_380_000_000),
            AssociatedAppFile(url: home.appendingPathComponent("Library/Caches/Google/Chrome"), kind: .cachesAndLogs, sizeBytes: 7_100_000_000),
            AssociatedAppFile(url: home.appendingPathComponent("Library/Preferences/com.google.Chrome.plist"), kind: .preferencesAndState, sizeBytes: 14_000),
            AssociatedAppFile(url: home.appendingPathComponent("Library/LaunchAgents/com.google.keystone.agent.plist"), kind: .launchHelpers, sizeBytes: 6_000)
        ]
        let slackFiles: [AssociatedAppFile] = [
            AssociatedAppFile(url: URL(fileURLWithPath: "/Applications/Slack.app"), kind: .appBundle, sizeBytes: 620_000_000),
            AssociatedAppFile(url: home.appendingPathComponent("Library/Application Support/Slack"), kind: .supportData, sizeBytes: 4_890_000_000),
            AssociatedAppFile(url: home.appendingPathComponent("Library/Caches/com.tinyspeck.slackmacgap"), kind: .cachesAndLogs, sizeBytes: 2_400_000_000),
            AssociatedAppFile(url: home.appendingPathComponent("Library/Preferences/com.tinyspeck.slackmacgap.plist"), kind: .preferencesAndState, sizeBytes: 10_000)
        ]
        let photoshopFiles: [AssociatedAppFile] = [
            AssociatedAppFile(url: URL(fileURLWithPath: "/Applications/Adobe Photoshop.app"), kind: .appBundle, sizeBytes: 3_900_000_000),
            AssociatedAppFile(url: home.appendingPathComponent("Library/Application Support/Adobe/Adobe Photoshop 2024"), kind: .supportData, sizeBytes: 2_180_000_000),
            AssociatedAppFile(url: home.appendingPathComponent("Library/Caches/com.adobe.Photoshop"), kind: .cachesAndLogs, sizeBytes: 1_650_000_000),
            AssociatedAppFile(url: home.appendingPathComponent("Library/Preferences/com.adobe.Photoshop.plist"), kind: .preferencesAndState, sizeBytes: 16_000),
            AssociatedAppFile(url: home.appendingPathComponent("Library/LaunchAgents/com.adobe.GC.Invoker-1.0.plist"), kind: .launchHelpers, sizeBytes: 4_000)
        ]
        let spotifyFiles: [AssociatedAppFile] = [
            AssociatedAppFile(url: URL(fileURLWithPath: "/Applications/Spotify.app"), kind: .appBundle, sizeBytes: 410_000_000),
            AssociatedAppFile(url: home.appendingPathComponent("Library/Application Support/Spotify"), kind: .supportData, sizeBytes: 772_000_000),
            AssociatedAppFile(url: home.appendingPathComponent("Library/Caches/com.spotify.client"), kind: .cachesAndLogs, sizeBytes: 6_300_000_000),
            AssociatedAppFile(url: home.appendingPathComponent("Library/Preferences/com.spotify.client.plist"), kind: .preferencesAndState, sizeBytes: 8_000)
        ]

        store.installedApps = [
            InstalledAppFootprint(
                name: "Docker Desktop",
                bundleURL: URL(fileURLWithPath: "/Applications/Docker.app"),
                bundleIdentifier: "com.docker.docker",
                version: "4.36.0",
                architecture: .appleSilicon,
                appBundleBytes: 6_200_000_000,
                supportAndContainerBytes: 18_400_000_000,
                cacheBytes: 1_200_000_000,
                relatedPaths: dockerFiles.filter { $0.kind != .appBundle && $0.kind != .cachesAndLogs }.map(\.url),
                cachePaths: dockerFiles.filter { $0.kind == .cachesAndLogs }.map(\.url),
                lastModified: now.addingTimeInterval(-3 * 86400),
                associatedFiles: dockerFiles,
                lastOpenedDate: now.addingTimeInterval(-2 * 86400),
                isAppleSystemApp: false
            ),
            InstalledAppFootprint(
                name: "Xcode",
                bundleURL: URL(fileURLWithPath: "/Applications/Xcode.app"),
                bundleIdentifier: "com.apple.dt.Xcode",
                version: "16.4",
                architecture: .universal,
                appBundleBytes: 15_400_000_000,
                supportAndContainerBytes: 3_100_000_000,
                cacheBytes: 4_800_000_000,
                relatedPaths: xcodeFiles.filter { $0.kind != .appBundle && $0.kind != .cachesAndLogs }.map(\.url),
                cachePaths: xcodeFiles.filter { $0.kind == .cachesAndLogs }.map(\.url),
                lastModified: now.addingTimeInterval(-9 * 86400),
                associatedFiles: xcodeFiles,
                lastOpenedDate: now.addingTimeInterval(-4 * 86400),
                isAppleSystemApp: false
            ),
            InstalledAppFootprint(
                name: "Google Chrome",
                bundleURL: URL(fileURLWithPath: "/Applications/Google Chrome.app"),
                bundleIdentifier: "com.google.Chrome",
                version: "132.0",
                architecture: .universal,
                appBundleBytes: 1_800_000_000,
                supportAndContainerBytes: 5_400_000_000,
                cacheBytes: 7_100_000_000,
                relatedPaths: chromeFiles.filter { $0.kind != .appBundle && $0.kind != .cachesAndLogs }.map(\.url),
                cachePaths: chromeFiles.filter { $0.kind == .cachesAndLogs }.map(\.url),
                lastModified: now.addingTimeInterval(-1 * 86400),
                associatedFiles: chromeFiles,
                lastOpenedDate: now.addingTimeInterval(-1 * 86400),
                isAppleSystemApp: false
            ),
            InstalledAppFootprint(
                name: "Slack",
                bundleURL: URL(fileURLWithPath: "/Applications/Slack.app"),
                bundleIdentifier: "com.tinyspeck.slackmacgap",
                version: "4.41.98",
                architecture: .universal,
                appBundleBytes: 620_000_000,
                supportAndContainerBytes: 4_900_000_000,
                cacheBytes: 2_400_000_000,
                relatedPaths: slackFiles.filter { $0.kind != .appBundle && $0.kind != .cachesAndLogs }.map(\.url),
                cachePaths: slackFiles.filter { $0.kind == .cachesAndLogs }.map(\.url),
                lastModified: now.addingTimeInterval(-12 * 86400),
                associatedFiles: slackFiles,
                lastOpenedDate: now.addingTimeInterval(-6 * 86400),
                isAppleSystemApp: false
            ),
            InstalledAppFootprint(
                name: "Adobe Photoshop 2024",
                bundleURL: URL(fileURLWithPath: "/Applications/Adobe Photoshop.app"),
                bundleIdentifier: "com.adobe.Photoshop",
                version: "25.1",
                architecture: .intelRosetta,
                appBundleBytes: 3_900_000_000,
                supportAndContainerBytes: 2_200_000_000,
                cacheBytes: 1_650_000_000,
                relatedPaths: photoshopFiles.filter { $0.kind != .appBundle && $0.kind != .cachesAndLogs }.map(\.url),
                cachePaths: photoshopFiles.filter { $0.kind == .cachesAndLogs }.map(\.url),
                lastModified: now.addingTimeInterval(-124 * 86400),
                associatedFiles: photoshopFiles,
                lastOpenedDate: now.addingTimeInterval(-124 * 86400),
                isAppleSystemApp: false
            ),
            InstalledAppFootprint(
                name: "Spotify",
                bundleURL: URL(fileURLWithPath: "/Applications/Spotify.app"),
                bundleIdentifier: "com.spotify.client",
                version: "1.2.52",
                architecture: .appleSilicon,
                appBundleBytes: 410_000_000,
                supportAndContainerBytes: 780_000_000,
                cacheBytes: 6_300_000_000,
                relatedPaths: spotifyFiles.filter { $0.kind != .appBundle && $0.kind != .cachesAndLogs }.map(\.url),
                cachePaths: spotifyFiles.filter { $0.kind == .cachesAndLogs }.map(\.url),
                lastModified: now.addingTimeInterval(-98 * 86400),
                associatedFiles: spotifyFiles,
                lastOpenedDate: now.addingTimeInterval(-98 * 86400),
                isAppleSystemApp: false
            )
        ]

        if let firstApp = store.installedApps.first {
            store.selectAppForInspection(firstApp)
        }

        store.orphanedLeftovers = [
            OrphanedLeftover(domainName: "com.adobe.CreativeCloud.old", locationKind: "Application Support", url: home.appendingPathComponent("Library/Application Support/com.adobe.CreativeCloud.old"), sizeBytes: 1_840_000_000, lastModified: now.addingTimeInterval(-190 * 86400)),
            OrphanedLeftover(domainName: "com.jetbrains.pycharm.ce", locationKind: "Caches", url: home.appendingPathComponent("Library/Caches/com.jetbrains.pycharm.ce"), sizeBytes: 1_120_000_000, lastModified: now.addingTimeInterval(-140 * 86400)),
            OrphanedLeftover(domainName: "com.loom.desktop", locationKind: "Containers", url: home.appendingPathComponent("Library/Containers/com.loom.desktop"), sizeBytes: 486_000_000, lastModified: now.addingTimeInterval(-230 * 86400))
        ]
        store.selectedOrphanPaths = Set(store.orphanedLeftovers.map(\.id))

        // Cleanup Rx Groups
        store.cleanupGroups = [
            CleanupGroup(
                kind: .oldInstallers,
                title: "Old App Installers & Disk Images",
                safetyNote: "Downloaded .dmg and .pkg installers you likely already finished installing",
                items: [
                    CleanupItem(url: home.appendingPathComponent("Downloads/macOS_SDK_Archive.xip"), name: "macOS_SDK_Archive.xip", subtitle: "~/Downloads", sizeBytes: 6_800_000_000, isSelected: true),
                    CleanupItem(url: home.appendingPathComponent("Downloads/DockerDesktop-arm64.dmg"), name: "DockerDesktop-arm64.dmg", subtitle: "~/Downloads", sizeBytes: 4_100_000_000, isSelected: true),
                    CleanupItem(url: home.appendingPathComponent("Downloads/Ollama-Installer.dmg"), name: "Ollama-Installer.dmg", subtitle: "~/Downloads", sizeBytes: 2_400_000_000, isSelected: true)
                ]
            ),
            CleanupGroup(
                kind: .developerCaches,
                title: "Developer & Build Caches",
                safetyNote: "Safe to clear · Rebuilds automatically on your next build or package install",
                items: [
                    CleanupItem(url: home.appendingPathComponent("Library/Developer/Xcode/DerivedData"), name: "Xcode DerivedData", subtitle: "~/Library/Developer/Xcode/DerivedData", sizeBytes: 14_800_000_000, isSelected: true),
                    CleanupItem(url: home.appendingPathComponent("Library/Caches/Homebrew"), name: "Homebrew Download Cache", subtitle: "~/Library/Caches/Homebrew", sizeBytes: 9_800_000_000, isSelected: true),
                    CleanupItem(url: home.appendingPathComponent("Library/Caches/pip"), name: "pip Package Cache", subtitle: "~/Library/Caches/pip", sizeBytes: 5_200_000_000, isSelected: true)
                ]
            ),
            CleanupGroup(
                kind: .appCaches,
                title: "App & Browser Caches",
                safetyNote: "Safe to clear · Temporary files only — passwords, cookies, and bookmarks stay intact",
                items: [
                    CleanupItem(url: home.appendingPathComponent("Library/Caches/Google"), name: "Google Chrome Cache", subtitle: "~/Library/Caches", sizeBytes: 7_100_000_000, isSelected: false),
                    CleanupItem(url: home.appendingPathComponent("Library/Caches/com.spotify.client"), name: "Spotify Audio Cache", subtitle: "~/Library/Caches", sizeBytes: 6_300_000_000, isSelected: false)
                ]
            ),
            CleanupGroup(
                kind: .logsAndCrashReports,
                title: "Logs & Crash Reports",
                safetyNote: "Safe to clear · Old diagnostic reports no longer needed by macOS",
                items: [
                    CleanupItem(url: home.appendingPathComponent("Library/Logs/DiagnosticReports"), name: "Diagnostic Reports", subtitle: "~/Library/Logs", sizeBytes: 640_000_000, isSelected: true)
                ]
            )
        ]

        // Startup Agents
        store.launchAgents = [
            LaunchAgentItem(label: "com.loom.desktop.updater", plistURL: home.appendingPathComponent("Library/LaunchAgents/com.loom.desktop.updater.plist"), scope: .userAgent, programPath: "/Applications/Loom.app/Contents/MacOS/LoomUpdater", runAtLoad: true, keepAlive: false, isEnabled: true, isRunningNow: false, isBrokenTarget: true, vendorName: "Loom"),
            LaunchAgentItem(label: "com.google.keystone.agent", plistURL: home.appendingPathComponent("Library/LaunchAgents/com.google.keystone.agent.plist"), scope: .userAgent, programPath: "/Library/Google/GoogleSoftwareUpdate/GoogleSoftwareUpdate.bundle", runAtLoad: true, keepAlive: false, isEnabled: true, isRunningNow: true, isBrokenTarget: false, vendorName: "Google"),
            LaunchAgentItem(label: "com.spotify.webhelper", plistURL: home.appendingPathComponent("Library/LaunchAgents/com.spotify.webhelper.plist"), scope: .userAgent, programPath: "/Applications/Spotify.app/Contents/MacOS/SpotifyWebHelper", runAtLoad: true, keepAlive: false, isEnabled: false, isRunningNow: false, isBrokenTarget: false, vendorName: "Spotify"),
            LaunchAgentItem(label: "com.docker.helper", plistURL: URL(fileURLWithPath: "/Library/LaunchDaemons/com.docker.helper.plist"), scope: .systemDaemon, programPath: "/Library/PrivilegedHelperTools/com.docker.helper", runAtLoad: true, keepAlive: true, isEnabled: true, isRunningNow: true, isBrokenTarget: false, vendorName: "Docker"),
            LaunchAgentItem(label: "com.microsoft.update.agent", plistURL: URL(fileURLWithPath: "/Library/LaunchAgents/com.microsoft.update.agent.plist"), scope: .systemAgent, programPath: "/Library/Application Support/Microsoft/MAU2.0/Microsoft AutoUpdate.app", runAtLoad: true, keepAlive: false, isEnabled: true, isRunningNow: false, isBrokenTarget: false, vendorName: "Microsoft")
        ]

        store.recomputeCheckupReport()
        return store
    }
}
