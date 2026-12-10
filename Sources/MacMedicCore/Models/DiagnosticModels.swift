import Foundation

public enum MedicSection: String, CaseIterable, Identifiable, Hashable {
    case checkup
    case storage
    case applications
    case cleanup
    case processes
    case startup
    case hardwareNetwork

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .checkup: return "Smart Checkup"
        case .storage: return "Storage X-Ray"
        case .cleanup: return "Quick Clean"
        case .applications: return "App Uninstaller"
        case .processes: return "Speed & Memory"
        case .startup: return "Startup Items"
        case .hardwareNetwork: return "Battery & Network"
        }
    }

    public var shortTitle: String {
        switch self {
        case .checkup: return "Checkup"
        case .storage: return "Storage"
        case .cleanup: return "Cleanup"
        case .applications: return "Apps"
        case .processes: return "Processes"
        case .startup: return "Startup"
        case .hardwareNetwork: return "Hardware"
        }
    }

    public var symbolName: String {
        switch self {
        case .checkup: return "stethoscope"
        case .storage: return "square.grid.2x2.fill"
        case .cleanup: return "sparkles"
        case .applications: return "square.stack.3d.up"
        case .processes: return "waveform.path.ecg"
        case .startup: return "bolt.badge.clock"
        case .hardwareNetwork: return "battery.100percent.bolt"
        }
    }

    public var shortcutKey: Character {
        switch self {
        case .checkup: return "1"
        case .storage: return "2"
        case .applications: return "3"
        case .cleanup: return "4"
        case .processes: return "5"
        case .startup: return "6"
        case .hardwareNetwork: return "7"
        }
    }
}

public enum SeverityLevel: Int, Comparable, Hashable {
    case healthy = 0
    case advisory = 1
    case warning = 2
    case critical = 3

    public static func < (lhs: SeverityLevel, rhs: SeverityLevel) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public var label: String {
        switch self {
        case .healthy: return "Healthy"
        case .advisory: return "Advisory"
        case .warning: return "Attention"
        case .critical: return "Critical"
        }
    }
}

public enum ThermalLevel: Int, Hashable {
    case nominal = 0
    case fair = 1
    case serious = 2
    case critical = 3

    public init(from state: ProcessInfo.ThermalState) {
        switch state {
        case .nominal: self = .nominal
        case .fair: self = .fair
        case .serious: self = .serious
        case .critical: self = .critical
        @unknown default: self = .nominal
        }
    }

    public var title: String {
        switch self {
        case .nominal: return "Cool & Unthrottled"
        case .fair: return "Warm · Full Speed"
        case .serious: return "Hot · Passive Throttling"
        case .critical: return "Critical · Heavy Throttling"
        }
    }

    public var shortLabel: String {
        switch self {
        case .nominal: return "Cool"
        case .fair: return "Warm"
        case .serious: return "Throttling"
        case .critical: return "Critical"
        }
    }

    public var severity: SeverityLevel {
        switch self {
        case .nominal: return .healthy
        case .fair: return .warning
        case .serious, .critical: return .critical
        }
    }
}

public enum MemoryPressureGrade: Int, Hashable {
    case normal = 1
    case warning = 2
    case critical = 4

    public var label: String {
        switch self {
        case .normal: return "Normal"
        case .warning: return "Elevated"
        case .critical: return "Critical"
        }
    }

    public var severity: SeverityLevel {
        switch self {
        case .normal: return .healthy
        case .warning: return .warning
        case .critical: return .critical
        }
    }
}

public struct MemoryBreakdown: Equatable {
    public var totalBytes: UInt64
    public var appBytes: UInt64
    public var wiredBytes: UInt64
    public var compressedBytes: UInt64
    public var cachedFilesBytes: UInt64
    public var freeBytes: UInt64
    public var swapUsedBytes: UInt64
    public var swapTotalBytes: UInt64
    public var pressureLevel: MemoryPressureGrade

    public init(
        totalBytes: UInt64 = 0,
        appBytes: UInt64 = 0,
        wiredBytes: UInt64 = 0,
        compressedBytes: UInt64 = 0,
        cachedFilesBytes: UInt64 = 0,
        freeBytes: UInt64 = 0,
        swapUsedBytes: UInt64 = 0,
        swapTotalBytes: UInt64 = 0,
        pressureLevel: MemoryPressureGrade = .normal
    ) {
        self.totalBytes = totalBytes
        self.appBytes = appBytes
        self.wiredBytes = wiredBytes
        self.compressedBytes = compressedBytes
        self.cachedFilesBytes = cachedFilesBytes
        self.freeBytes = freeBytes
        self.swapUsedBytes = swapUsedBytes
        self.swapTotalBytes = swapTotalBytes
        self.pressureLevel = pressureLevel
    }

    public var activeUsedBytes: UInt64 {
        min(totalBytes, appBytes + wiredBytes + compressedBytes)
    }

    public var activeUsedFraction: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1.0, Double(activeUsedBytes) / Double(totalBytes))
    }

    public var totalOccupiedFraction: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1.0, Double(activeUsedBytes + cachedFilesBytes) / Double(totalBytes))
    }
}

public struct StorageVolumeMetrics: Equatable {
    public var totalBytes: UInt64
    public var usedBytes: UInt64
    public var purgeableBytes: UInt64
    public var strictFreeBytes: UInt64

    public init(
        totalBytes: UInt64 = 0,
        usedBytes: UInt64 = 0,
        purgeableBytes: UInt64 = 0,
        strictFreeBytes: UInt64 = 0
    ) {
        self.totalBytes = totalBytes
        self.usedBytes = usedBytes
        self.purgeableBytes = purgeableBytes
        self.strictFreeBytes = strictFreeBytes
    }

    public var availableWithPurgeableBytes: UInt64 {
        strictFreeBytes &+ purgeableBytes
    }

    public var usedFraction: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1.0, max(0.0, Double(usedBytes) / Double(totalBytes)))
    }

    public var strictUsedFraction: Double {
        guard totalBytes > 0 else { return 0 }
        let strictUsed = totalBytes > strictFreeBytes ? (totalBytes - strictFreeBytes) : 0
        return min(1.0, max(0.0, Double(strictUsed) / Double(totalBytes)))
    }

    public var strictFreeFraction: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1.0, max(0.0, Double(strictFreeBytes) / Double(totalBytes)))
    }
}

public struct SystemVitalsSnapshot: Equatable {
    public var timestamp: Date
    public var chipBrand: String
    public var totalCores: Int
    public var pCoreCount: Int
    public var eCoreCount: Int
    public var cpuTotalPercent: Double
    public var cpuSystemPercent: Double
    public var cpuUserPercent: Double
    public var pCoreUsagePercent: Double
    public var eCoreUsagePercent: Double
    public var perCoreUsage: [Double]
    public var memory: MemoryBreakdown
    public var storage: StorageVolumeMetrics
    public var thermalState: ThermalLevel
    public var uptimeSeconds: TimeInterval

    public init(
        timestamp: Date = Date(),
        chipBrand: String = "Apple Silicon",
        totalCores: Int = 8,
        pCoreCount: Int = 4,
        eCoreCount: Int = 4,
        cpuTotalPercent: Double = 0,
        cpuSystemPercent: Double = 0,
        cpuUserPercent: Double = 0,
        pCoreUsagePercent: Double = 0,
        eCoreUsagePercent: Double = 0,
        perCoreUsage: [Double] = [],
        memory: MemoryBreakdown = MemoryBreakdown(),
        storage: StorageVolumeMetrics = StorageVolumeMetrics(),
        thermalState: ThermalLevel = .nominal,
        uptimeSeconds: TimeInterval = 0
    ) {
        self.timestamp = timestamp
        self.chipBrand = chipBrand
        self.totalCores = totalCores
        self.pCoreCount = pCoreCount
        self.eCoreCount = eCoreCount
        self.cpuTotalPercent = cpuTotalPercent
        self.cpuSystemPercent = cpuSystemPercent
        self.cpuUserPercent = cpuUserPercent
        self.pCoreUsagePercent = pCoreUsagePercent
        self.eCoreUsagePercent = eCoreUsagePercent
        self.perCoreUsage = perCoreUsage
        self.memory = memory
        self.storage = storage
        self.thermalState = thermalState
        self.uptimeSeconds = uptimeSeconds
    }
}

public struct BatteryVitals: Equatable {
    public var isPresent: Bool
    public var isTelemetryRestricted: Bool
    public var chargePercent: Int
    public var healthPercent: Double
    public var cycleCount: Int
    public var designCapacitymAh: Int
    public var currentMaxCapacitymAh: Int
    public var voltageMillivolts: Int
    public var amperageMilliamps: Int
    public var wattage: Double
    public var temperatureCelsius: Double?
    public var isCharging: Bool
    public var isPluggedIn: Bool
    public var timeRemainingMinutes: Int?
    public var condition: String

    public init(
        isPresent: Bool = false,
        isTelemetryRestricted: Bool = false,
        chargePercent: Int = 0,
        healthPercent: Double = 100.0,
        cycleCount: Int = 0,
        designCapacitymAh: Int = 0,
        currentMaxCapacitymAh: Int = 0,
        voltageMillivolts: Int = 0,
        amperageMilliamps: Int = 0,
        wattage: Double = 0,
        temperatureCelsius: Double? = nil,
        isCharging: Bool = false,
        isPluggedIn: Bool = false,
        timeRemainingMinutes: Int? = nil,
        condition: String = "Normal"
    ) {
        self.isPresent = isPresent
        self.isTelemetryRestricted = isTelemetryRestricted
        self.chargePercent = chargePercent
        self.healthPercent = healthPercent
        self.cycleCount = cycleCount
        self.designCapacitymAh = designCapacitymAh
        self.currentMaxCapacitymAh = currentMaxCapacitymAh
        self.voltageMillivolts = voltageMillivolts
        self.amperageMilliamps = amperageMilliamps
        self.wattage = wattage
        self.temperatureCelsius = temperatureCelsius
        self.isCharging = isCharging
        self.isPluggedIn = isPluggedIn
        self.timeRemainingMinutes = timeRemainingMinutes
        self.condition = condition
    }
}

public struct ProcessRecord: Identifiable, Equatable {
    public var id: Int32 { pid }
    public var pid: Int32
    public var ppid: Int32
    public var name: String
    public var executablePath: String
    public var bundleIdentifier: String?
    public var isGUIApp: Bool
    public var cpuPercent: Double
    public var residentBytes: UInt64
    public var threadCount: Int32
    public var uid: uid_t
    public var impact: SeverityLevel
    public var isProtectedSystemProcess: Bool

    public init(
        pid: Int32,
        ppid: Int32,
        name: String,
        executablePath: String,
        bundleIdentifier: String? = nil,
        isGUIApp: Bool = false,
        cpuPercent: Double = 0,
        residentBytes: UInt64 = 0,
        threadCount: Int32 = 0,
        uid: uid_t = 0,
        impact: SeverityLevel = .healthy,
        isProtectedSystemProcess: Bool = false
    ) {
        self.pid = pid
        self.ppid = ppid
        self.name = name
        self.executablePath = executablePath
        self.bundleIdentifier = bundleIdentifier
        self.isGUIApp = isGUIApp
        self.cpuPercent = cpuPercent
        self.residentBytes = residentBytes
        self.threadCount = threadCount
        self.uid = uid
        self.impact = impact
        self.isProtectedSystemProcess = isProtectedSystemProcess
    }
}

public enum FileCategory: String, CaseIterable, Identifiable, Hashable {
    case applications
    case developerAndCaches
    case media
    case archivesAndInstallers
    case documentsAndCode
    case containersAndData
    case other

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .applications: return "Applications"
        case .developerAndCaches: return "Developer & Caches"
        case .media: return "Videos, Photos & Audio"
        case .archivesAndInstallers: return "Installers & Archives"
        case .documentsAndCode: return "Documents & Source"
        case .containersAndData: return "App Data & Containers"
        case .other: return "Other Files"
        }
    }

    public var symbolName: String {
        switch self {
        case .applications: return "app.badge"
        case .developerAndCaches: return "hammer"
        case .media: return "film"
        case .archivesAndInstallers: return "archivebox"
        case .documentsAndCode: return "doc.text"
        case .containersAndData: return "shippingbox"
        case .other: return "folder"
        }
    }

    public static func classify(url: URL, isPackage: Bool = false) -> FileCategory {
        let pathLower = url.path.lowercased()
        let ext = url.pathExtension.lowercased()

        if ext == "app" || pathLower.hasPrefix("/applications/") {
            return .applications
        }
        if pathLower.contains("/library/caches/")
            || pathLower.contains("/deriveddata/")
            || pathLower.contains("/coresimulator/")
            || pathLower.contains("/.npm/")
            || pathLower.contains("/.cargo/")
            || pathLower.contains("/.gradle/")
            || pathLower.contains("/homebrew/")
            || pathLower.contains("/node_modules/") {
            return .developerAndCaches
        }
        if pathLower.contains("/library/containers/")
            || pathLower.contains("/library/group containers/")
            || pathLower.contains("/library/application support/")
            || pathLower.contains("/library/mail/")
            || pathLower.contains("/library/messages/") {
            return .containersAndData
        }
        if ["dmg", "pkg", "mpkg", "iso", "zip", "tar", "gz", "tgz", "7z", "rar", "xz", "ipsw", "xip"].contains(ext) {
            return .archivesAndInstallers
        }
        if ["mov", "mp4", "mkv", "avi", "m4v", "webm", "jpg", "jpeg", "png", "heic", "raw", "dng", "tiff", "psd", "mp3", "wav", "flac", "aiff", "m4a", "photoslibrary"].contains(ext) {
            return .media
        }
        if ["pdf", "doc", "docx", "pages", "key", "numbers", "xlsx", "pptx", "md", "txt", "swift", "ts", "tsx", "js", "py", "rs", "go", "json", "csv", "sqlite", "db"].contains(ext) {
            return .documentsAndCode
        }
        if isPackage {
            return .applications
        }
        return .other
    }
}

public struct StorageNode: Identifiable, Equatable {
    public var id: String
    public var url: URL
    public var name: String
    public var sizeBytes: UInt64
    public var isDirectory: Bool
    public var isPackage: Bool
    public var category: FileCategory
    public var lastModified: Date?
    public var lastAccessed: Date?
    public var fileCount: Int
    public var children: [StorageNode]

    public init(
        id: String? = nil,
        url: URL,
        name: String,
        sizeBytes: UInt64,
        isDirectory: Bool,
        isPackage: Bool = false,
        category: FileCategory = .other,
        lastModified: Date? = nil,
        lastAccessed: Date? = nil,
        fileCount: Int = 1,
        children: [StorageNode] = []
    ) {
        self.id = id ?? url.path
        self.url = url
        self.name = name
        self.sizeBytes = sizeBytes
        self.isDirectory = isDirectory
        self.isPackage = isPackage
        self.category = category
        self.lastModified = lastModified
        self.lastAccessed = lastAccessed
        self.fileCount = fileCount
        self.children = children
    }
}

public struct LargeFileItem: Identifiable, Equatable {
    public var id: String { url.path }
    public var url: URL
    public var name: String
    public var sizeBytes: UInt64
    public var category: FileCategory
    public var lastOpenedOrModified: Date
    public var daysSinceTouched: Int
    public var isStale: Bool
    public var isInstaller: Bool

    public init(
        url: URL,
        name: String,
        sizeBytes: UInt64,
        category: FileCategory,
        lastOpenedOrModified: Date,
        daysSinceTouched: Int,
        isStale: Bool,
        isInstaller: Bool
    ) {
        self.url = url
        self.name = name
        self.sizeBytes = sizeBytes
        self.category = category
        self.lastOpenedOrModified = lastOpenedOrModified
        self.daysSinceTouched = daysSinceTouched
        self.isStale = isStale
        self.isInstaller = isInstaller
    }
}

public struct CategoryTally: Identifiable, Equatable {
    public var id: FileCategory { category }
    public var category: FileCategory
    public var sizeBytes: UInt64
    public var fileCount: Int
    public var topItems: [StorageNode]

    public init(category: FileCategory, sizeBytes: UInt64, fileCount: Int, topItems: [StorageNode] = []) {
        self.category = category
        self.sizeBytes = sizeBytes
        self.fileCount = fileCount
        self.topItems = topItems
    }
}

public struct ExtensionTally: Identifiable, Equatable {
    public var id: String { ext }
    public var ext: String
    public var sizeBytes: UInt64
    public var fileCount: Int

    public init(ext: String, sizeBytes: UInt64, fileCount: Int) {
        self.ext = ext
        self.sizeBytes = sizeBytes
        self.fileCount = fileCount
    }
}

public struct StorageScanResult: Equatable {
    public var root: StorageNode
    public var largeFiles: [LargeFileItem]
    public var categoryTallies: [CategoryTally]
    public var extensionTallies: [ExtensionTally]
    public var totalScannedFiles: Int
    public var durationSeconds: TimeInterval

    public init(
        root: StorageNode,
        largeFiles: [LargeFileItem] = [],
        categoryTallies: [CategoryTally] = [],
        extensionTallies: [ExtensionTally] = [],
        totalScannedFiles: Int = 0,
        durationSeconds: TimeInterval = 0
    ) {
        self.root = root
        self.largeFiles = largeFiles
        self.categoryTallies = categoryTallies
        self.extensionTallies = extensionTallies
        self.totalScannedFiles = totalScannedFiles
        self.durationSeconds = durationSeconds
    }
}

public struct StorageScanProgress: Equatable {
    public var scannedFiles: Int
    public var bytesTallied: UInt64
    public var currentDirectory: String

    public init(scannedFiles: Int = 0, bytesTallied: UInt64 = 0, currentDirectory: String = "") {
        self.scannedFiles = scannedFiles
        self.bytesTallied = bytesTallied
        self.currentDirectory = currentDirectory
    }
}

public struct TreemapRect: Identifiable, Equatable {
    public var id: String
    public var node: StorageNode
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double
    public var fractionOfParent: Double

    public init(id: String, node: StorageNode, x: Double, y: Double, width: Double, height: Double, fractionOfParent: Double) {
        self.id = id
        self.node = node
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.fractionOfParent = fractionOfParent
    }

    public var cgRect: CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }
}

public struct SunburstArc: Identifiable, Equatable {
    public var id: String
    public var node: StorageNode
    public var depth: Int
    public var startAngleRadians: Double
    public var endAngleRadians: Double
    public var fractionOfRoot: Double

    public init(id: String, node: StorageNode, depth: Int, startAngleRadians: Double, endAngleRadians: Double, fractionOfRoot: Double) {
        self.id = id
        self.node = node
        self.depth = depth
        self.startAngleRadians = startAngleRadians
        self.endAngleRadians = endAngleRadians
        self.fractionOfRoot = fractionOfRoot
    }

    public var sweepRadians: Double {
        endAngleRadians - startAngleRadians
    }
}

public enum AppArchitecture: String, Equatable {
    case appleSilicon = "Apple Silicon"
    case universal = "Universal"
    case intelRosetta = "Intel · Rosetta"
    case unknown = "Unknown"
}

public enum AppFileKind: String, CaseIterable, Identifiable, Equatable {
    case appBundle = "Application Bundle"
    case supportData = "App Data & Containers"
    case cachesAndLogs = "Caches & Logs"
    case preferencesAndState = "Preferences & Saved State"
    case launchHelpers = "Login & Background Helpers"

    public var id: String { rawValue }

    public var symbolName: String {
        switch self {
        case .appBundle: return "app.badge"
        case .supportData: return "folder.fill"
        case .cachesAndLogs: return "internaldrive"
        case .preferencesAndState: return "slider.horizontal.3"
        case .launchHelpers: return "bolt.badge.clock"
        }
    }
}

public struct AssociatedAppFile: Identifiable, Equatable {
    public var id: String { url.path }
    public var url: URL
    public var kind: AppFileKind
    public var sizeBytes: UInt64

    public init(url: URL, kind: AppFileKind, sizeBytes: UInt64) {
        self.url = url
        self.kind = kind
        self.sizeBytes = sizeBytes
    }
}

public struct InstalledAppFootprint: Identifiable, Equatable {
    public var id: String { bundleURL.path }
    public var name: String
    public var bundleURL: URL
    public var bundleIdentifier: String
    public var version: String
    public var architecture: AppArchitecture
    public var appBundleBytes: UInt64
    public var supportAndContainerBytes: UInt64
    public var cacheBytes: UInt64
    public var relatedPaths: [URL]
    public var cachePaths: [URL]
    public var lastModified: Date?
    public var associatedFiles: [AssociatedAppFile]
    public var lastOpenedDate: Date?
    public var isAppleSystemApp: Bool

    public var totalBytes: UInt64 {
        appBundleBytes &+ supportAndContainerBytes &+ cacheBytes
    }

    public var daysSinceOpened: Int? {
        guard let date = lastOpenedDate else { return nil }
        let days = Calendar.current.dateComponents([.day], from: date, to: Date()).day ?? 0
        return max(0, days)
    }

    public init(
        name: String,
        bundleURL: URL,
        bundleIdentifier: String,
        version: String,
        architecture: AppArchitecture,
        appBundleBytes: UInt64,
        supportAndContainerBytes: UInt64,
        cacheBytes: UInt64,
        relatedPaths: [URL] = [],
        cachePaths: [URL] = [],
        lastModified: Date? = nil,
        associatedFiles: [AssociatedAppFile] = [],
        lastOpenedDate: Date? = nil,
        isAppleSystemApp: Bool = false
    ) {
        self.name = name
        self.bundleURL = bundleURL
        self.bundleIdentifier = bundleIdentifier
        self.version = version
        self.architecture = architecture
        self.appBundleBytes = appBundleBytes
        self.supportAndContainerBytes = supportAndContainerBytes
        self.cacheBytes = cacheBytes
        self.relatedPaths = relatedPaths
        self.cachePaths = cachePaths
        self.lastModified = lastModified
        self.associatedFiles = associatedFiles
        self.lastOpenedDate = lastOpenedDate
        self.isAppleSystemApp = isAppleSystemApp
    }
}

public struct OrphanedLeftover: Identifiable, Equatable {
    public var id: String { url.path }
    public var domainName: String
    public var locationKind: String
    public var url: URL
    public var sizeBytes: UInt64
    public var lastModified: Date?

    public init(domainName: String, locationKind: String, url: URL, sizeBytes: UInt64, lastModified: Date? = nil) {
        self.domainName = domainName
        self.locationKind = locationKind
        self.url = url
        self.sizeBytes = sizeBytes
        self.lastModified = lastModified
    }
}

public enum CleanupGroupKind: String, CaseIterable, Identifiable, Hashable {
    case oldInstallers
    case developerCaches
    case appCaches
    case logsAndCrashReports
    case trashBin

    public var id: String { rawValue }
}

public struct CleanupItem: Identifiable, Equatable {
    public var id: String { url.path }
    public var url: URL
    public var name: String
    public var subtitle: String
    public var sizeBytes: UInt64
    public var isSelected: Bool

    public init(url: URL, name: String, subtitle: String, sizeBytes: UInt64, isSelected: Bool = true) {
        self.url = url
        self.name = name
        self.subtitle = subtitle
        self.sizeBytes = sizeBytes
        self.isSelected = isSelected
    }
}

public struct CleanupGroup: Identifiable, Equatable {
    public var id: CleanupGroupKind { kind }
    public var kind: CleanupGroupKind
    public var title: String
    public var safetyNote: String
    public var isActionableTrash: Bool
    public var items: [CleanupItem]

    public var totalBytes: UInt64 {
        items.reduce(0) { $0 &+ $1.sizeBytes }
    }

    public var selectedBytes: UInt64 {
        items.filter(\.isSelected).reduce(0) { $0 &+ $1.sizeBytes }
    }

    public init(kind: CleanupGroupKind, title: String, safetyNote: String, isActionableTrash: Bool = true, items: [CleanupItem]) {
        self.kind = kind
        self.title = title
        self.safetyNote = safetyNote
        self.isActionableTrash = isActionableTrash
        self.items = items
    }
}

public enum LaunchAgentScope: String, CaseIterable, Identifiable, Hashable {
    case userAgent = "User Login Agent"
    case systemAgent = "System Agent"
    case systemDaemon = "System Daemon"

    public var id: String { rawValue }
}

public struct LaunchAgentItem: Identifiable, Equatable {
    public var id: String { plistURL.path }
    public var label: String
    public var plistURL: URL
    public var scope: LaunchAgentScope
    public var programPath: String?
    public var runAtLoad: Bool
    public var keepAlive: Bool
    public var isEnabled: Bool
    public var isRunningNow: Bool
    public var isBrokenTarget: Bool
    public var vendorName: String

    public init(
        label: String,
        plistURL: URL,
        scope: LaunchAgentScope,
        programPath: String?,
        runAtLoad: Bool,
        keepAlive: Bool,
        isEnabled: Bool,
        isRunningNow: Bool,
        isBrokenTarget: Bool,
        vendorName: String
    ) {
        self.label = label
        self.plistURL = plistURL
        self.scope = scope
        self.programPath = programPath
        self.runAtLoad = runAtLoad
        self.keepAlive = keepAlive
        self.isEnabled = isEnabled
        self.isRunningNow = isRunningNow
        self.isBrokenTarget = isBrokenTarget
        self.vendorName = vendorName
    }
}

public struct ListeningPortItem: Identifiable, Equatable {
    public var id: String { "\(pid):\(port):\(bindAddress)" }
    public var port: Int
    public var bindAddress: String
    public var isExposedExternally: Bool
    public var pid: Int32
    public var processName: String
    public var executablePath: String

    public init(port: Int, bindAddress: String, isExposedExternally: Bool, pid: Int32, processName: String, executablePath: String) {
        self.port = port
        self.bindAddress = bindAddress
        self.isExposedExternally = isExposedExternally
        self.pid = pid
        self.processName = processName
        self.executablePath = executablePath
    }
}

public struct NetworkSnapshot: Equatable {
    public var downloadBytesPerSec: Double
    public var uploadBytesPerSec: Double
    public var totalSessionInBytes: UInt64
    public var totalSessionOutBytes: UInt64
    public var primaryIP: String
    public var dnsLatencyMs: Double?
    public var httpsLatencyMs: Double?
    public var isOnline: Bool
    public var listeningPorts: [ListeningPortItem]

    public init(
        downloadBytesPerSec: Double = 0,
        uploadBytesPerSec: Double = 0,
        totalSessionInBytes: UInt64 = 0,
        totalSessionOutBytes: UInt64 = 0,
        primaryIP: String = "—",
        dnsLatencyMs: Double? = nil,
        httpsLatencyMs: Double? = nil,
        isOnline: Bool = false,
        listeningPorts: [ListeningPortItem] = []
    ) {
        self.downloadBytesPerSec = downloadBytesPerSec
        self.uploadBytesPerSec = uploadBytesPerSec
        self.totalSessionInBytes = totalSessionInBytes
        self.totalSessionOutBytes = totalSessionOutBytes
        self.primaryIP = primaryIP
        self.dnsLatencyMs = dnsLatencyMs
        self.httpsLatencyMs = httpsLatencyMs
        self.isOnline = isOnline
        self.listeningPorts = listeningPorts
    }
}

public struct PrescriptionItem: Identifiable, Equatable {
    public var id: String
    public var title: String
    public var diagnosis: String
    public var actionLabel: String
    public var targetSection: MedicSection
    public var severity: SeverityLevel
    public var potentialSavingsBytes: UInt64?

    public init(
        id: String,
        title: String,
        diagnosis: String,
        actionLabel: String,
        targetSection: MedicSection,
        severity: SeverityLevel,
        potentialSavingsBytes: UInt64? = nil
    ) {
        self.id = id
        self.title = title
        self.diagnosis = diagnosis
        self.actionLabel = actionLabel
        self.targetSection = targetSection
        self.severity = severity
        self.potentialSavingsBytes = potentialSavingsBytes
    }
}

public struct CheckupReport: Equatable {
    public var healthScore: Int
    public var headline: String
    public var narrativeRx: String
    public var severity: SeverityLevel
    public var prescriptions: [PrescriptionItem]

    public init(
        healthScore: Int = 100,
        headline: String = "All Systems Nominal",
        narrativeRx: String = "Your MacBook Air is running cool and efficiently with healthy headroom.",
        severity: SeverityLevel = .healthy,
        prescriptions: [PrescriptionItem] = []
    ) {
        self.healthScore = healthScore
        self.headline = headline
        self.narrativeRx = narrativeRx
        self.severity = severity
        self.prescriptions = prescriptions
    }
}

public enum ByteFormatterHelper {
    public static func formatBytes(_ bytes: UInt64) -> String {
        let b = Double(bytes)
        if b >= 1_000_000_000_000 {
            return String(format: "%.2f TB", b / 1_000_000_000_000)
        } else if b >= 1_000_000_000 {
            let gb = b / 1_000_000_000
            return gb >= 100 ? String(format: "%.1f GB", gb) : String(format: "%.2f GB", gb)
        } else if b >= 1_000_000 {
            let mb = b / 1_000_000
            return mb >= 100 ? String(format: "%.0f MB", mb) : String(format: "%.1f MB", mb)
        } else if b >= 1_000 {
            return String(format: "%.0f KB", b / 1_000)
        } else {
            return "\(bytes) B"
        }
    }

    public static func formatMemory(_ bytes: UInt64) -> String {
        let gib = Double(bytes) / 1_073_741_824.0
        if gib >= 1.0 {
            return gib >= 10 ? String(format: "%.1f GB", gib) : String(format: "%.2f GB", gib)
        }
        let mib = Double(bytes) / 1_048_576.0
        if mib >= 1.0 {
            return String(format: "%.0f MB", mib)
        }
        return String(format: "%.0f KB", Double(bytes) / 1024.0)
    }

    public static func formatRate(_ bytesPerSec: Double) -> String {
        let v = max(0, bytesPerSec)
        if v >= 1_000_000_000 {
            return String(format: "%.2f GB/s", v / 1_000_000_000)
        } else if v >= 1_000_000 {
            return String(format: "%.1f MB/s", v / 1_000_000)
        } else if v >= 1_000 {
            return String(format: "%.0f KB/s", v / 1_000)
        } else {
            return String(format: "%.0f B/s", v)
        }
    }

    public static func formatUptime(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let days = total / 86400
        let hours = (total % 86400) / 3600
        let mins = (total % 3600) / 60
        if days > 0 {
            return "\(days)d \(hours)h \(mins)m"
        } else if hours > 0 {
            return "\(hours)h \(mins)m"
        } else {
            return "\(mins)m"
        }
    }
}
