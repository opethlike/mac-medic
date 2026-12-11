import Foundation
import Darwin

public final class SystemVitalsService {
    private struct CoreTicks {
        var user: UInt32
        var system: UInt32
        var idle: UInt32
        var nice: UInt32
    }

    private struct PurgeableCacheState {
        var importantAvailable: Int64?
        var fallbackTotalCapacity: UInt64?
        var fallbackAvailableCapacity: UInt64?
        var lastUpdated: ContinuousClock.Instant?
        var isFetching: Bool = false
        var generation: UInt64 = 0
    }

    private let chipBrand: String
    private let totalCores: Int
    private let pCoreCount: Int
    private let eCoreCount: Int
    private let totalMemoryBytes: UInt64
    private let bootTimestamp: TimeInterval
    private let storageDataPath: String
    private let homeURL: URL
    private let purgeableCacheTTL: Duration
    private let volumeFetcher: @Sendable (URL) -> (importantAvailable: Int64?, totalCapacity: UInt64?, availableCapacity: UInt64?)
    private let purgeableLock = NSLock()
    private var purgeableCache = PurgeableCacheState()
    private var previousCoreTicks: [CoreTicks] = []

    public init(
        purgeableCacheTTL: TimeInterval = 30.0,
        purgeableSpaceFetcher: (@Sendable (URL) -> Int64?)? = nil
    ) {
        self.chipBrand = Self.sysctlString("machdep.cpu.brand_string") ?? "Apple Silicon"
        let ncpu = Self.sysctlInt("hw.ncpu") ?? ProcessInfo.processInfo.processorCount
        self.totalCores = max(1, ncpu)
        let pCores = Self.sysctlInt("hw.perflevel0.logicalcpu") ?? 0
        let eCores = Self.sysctlInt("hw.perflevel1.logicalcpu") ?? 0
        if pCores > 0 && eCores > 0 && (pCores + eCores) == ncpu {
            self.pCoreCount = pCores
            self.eCoreCount = eCores
        } else {
            self.pCoreCount = max(1, ncpu / 2)
            self.eCoreCount = max(0, ncpu - self.pCoreCount)
        }
        self.totalMemoryBytes = Self.sysctlUInt64("hw.memsize") ?? ProcessInfo.processInfo.physicalMemory
        self.bootTimestamp = Self.readBootTime()
        let homePath = NSHomeDirectory()
        self.storageDataPath = FileManager.default.fileExists(atPath: "/System/Volumes/Data")
            ? "/System/Volumes/Data"
            : homePath
        self.homeURL = URL(fileURLWithPath: homePath)
        self.purgeableCacheTTL = .seconds(max(0, purgeableCacheTTL))
        if let customFetcher = purgeableSpaceFetcher {
            self.volumeFetcher = { url in
                (customFetcher(url), nil, nil)
            }
        } else {
            self.volumeFetcher = { url in
                let vals = try? url.resourceValues(forKeys: [
                    .volumeTotalCapacityKey,
                    .volumeAvailableCapacityKey,
                    .volumeAvailableCapacityForImportantUsageKey
                ])
                let totalCap = vals?.volumeTotalCapacity.flatMap { $0 > 0 ? UInt64($0) : nil }
                let availCap = vals?.volumeAvailableCapacity.flatMap { $0 > 0 ? UInt64($0) : nil }
                return (vals?.volumeAvailableCapacityForImportantUsage, totalCap, availCap)
            }
        }
        _ = readCPULoad() // Prime delta baseline
    }

    public func invalidatePurgeableCache() {
        purgeableLock.lock()
        purgeableCache.generation &+= 1
        purgeableCache.lastUpdated = nil
        purgeableCache.isFetching = false
        purgeableLock.unlock()
    }

    public func sample() -> SystemVitalsSnapshot {
        let cpu = readCPULoad()
        let mem = readMemoryBreakdown()
        let storage = readStorageMetrics()
        let thermal = ThermalLevel(from: ProcessInfo.processInfo.thermalState)
        let uptime = max(0, Date().timeIntervalSince1970 - bootTimestamp)

        return SystemVitalsSnapshot(
            timestamp: Date(),
            chipBrand: chipBrand,
            totalCores: totalCores,
            pCoreCount: pCoreCount,
            eCoreCount: eCoreCount,
            cpuTotalPercent: cpu.total,
            cpuSystemPercent: cpu.system,
            cpuUserPercent: cpu.user,
            pCoreUsagePercent: cpu.pAvg,
            eCoreUsagePercent: cpu.eAvg,
            perCoreUsage: cpu.perCore,
            memory: mem,
            storage: storage,
            thermalState: thermal,
            uptimeSeconds: uptime
        )
    }

    public static func computeStorageMetrics(
        total: UInt64,
        strictFree: UInt64,
        importantAvailable: Int64?
    ) -> StorageVolumeMetrics {
        guard total > 0 else {
            return StorageVolumeMetrics()
        }
        let clampedFree = min(total, strictFree)
        let important = UInt64(max(0, importantAvailable ?? 0))
        let effectiveImportant = min(total, max(clampedFree, important))
        let purgeable = effectiveImportant > clampedFree ? (effectiveImportant - clampedFree) : 0
        let used = total > (clampedFree + purgeable) ? (total - clampedFree - purgeable) : 0
        return StorageVolumeMetrics(
            totalBytes: total,
            usedBytes: used,
            purgeableBytes: purgeable,
            strictFreeBytes: clampedFree
        )
    }

    private func readCPULoad() -> (total: Double, user: Double, system: Double, pAvg: Double, eAvg: Double, perCore: [Double]) {
        var cpuCount: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var cpuMsgCount: mach_msg_type_number_t = 0

        let kr = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &cpuCount,
            &cpuInfo,
            &cpuMsgCount
        )
        guard kr == KERN_SUCCESS, let info = cpuInfo else {
            return (0, 0, 0, 0, 0, [])
        }
        defer {
            let size = vm_size_t(Int(cpuMsgCount) * MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), size)
        }

        let count = Int(cpuCount)
        var currentTicks: [CoreTicks] = []
        currentTicks.reserveCapacity(count)

        for i in 0..<count {
            let base = i * Int(CPU_STATE_MAX)
            let user = UInt32(bitPattern: info[base + Int(CPU_STATE_USER)])
            let sys = UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)])
            let idle = UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)])
            let nice = UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)])
            currentTicks.append(CoreTicks(user: user, system: sys, idle: idle, nice: nice))
        }

        defer { previousCoreTicks = currentTicks }

        guard previousCoreTicks.count == currentTicks.count else {
            return (0, 0, 0, 0, 0, Array(repeating: 0, count: count))
        }

        var perCore: [Double] = []
        perCore.reserveCapacity(count)
        var sumUser: Double = 0
        var sumSys: Double = 0
        var sumAll: Double = 0

        for i in 0..<count {
            let cur = currentTicks[i]
            let prev = previousCoreTicks[i]
            let dUser = Double(cur.user &- prev.user) + Double(cur.nice &- prev.nice)
            let dSys = Double(cur.system &- prev.system)
            let dIdle = Double(cur.idle &- prev.idle)
            let dTotal = dUser + dSys + dIdle
            if dTotal > 0 {
                let busy = ((dUser + dSys) / dTotal) * 100.0
                perCore.append(min(100.0, max(0.0, busy)))
                sumUser += dUser
                sumSys += dSys
                sumAll += dTotal
            } else {
                perCore.append(0.0)
            }
        }

        let totalPct = sumAll > 0 ? min(100.0, ((sumUser + sumSys) / sumAll) * 100.0) : 0
        let userPct = sumAll > 0 ? min(100.0, (sumUser / sumAll) * 100.0) : 0
        let sysPct = sumAll > 0 ? min(100.0, (sumSys / sumAll) * 100.0) : 0

        // On Apple Silicon, perflevel1 (E-cores) typically appear first in Mach processor_info on M-series,
        // or P-cores first on some configs; compute clean cluster averages clamped safely to perCore bounds.
        let pSliceCount = min(pCoreCount, perCore.count)
        let eSliceCount = min(eCoreCount, max(0, perCore.count - pSliceCount))
        let eSlice = eSliceCount > 0 ? Array(perCore.prefix(eSliceCount)) : []
        let pSlice = pSliceCount > 0 ? Array(perCore.suffix(pSliceCount)) : perCore

        let pAvg = pSlice.isEmpty ? totalPct : pSlice.reduce(0, +) / Double(pSlice.count)
        let eAvg = eSlice.isEmpty ? totalPct : eSlice.reduce(0, +) / Double(eSlice.count)

        return (totalPct, userPct, sysPct, pAvg, eAvg, perCore)
    }

    private func readMemoryBreakdown() -> MemoryBreakdown {
        var vmInfo = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &vmInfo) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, intPtr, &count)
            }
        }

        var pageSize: vm_size_t = 16384
        host_page_size(mach_host_self(), &pageSize)
        let page = UInt64(pageSize)

        var wired: UInt64 = 0
        var compressed: UInt64 = 0
        var cached: UInt64 = 0
        var appMem: UInt64 = 0
        var freeMem: UInt64 = 0

        if kr == KERN_SUCCESS {
            wired = UInt64(vmInfo.wire_count) * page
            compressed = UInt64(vmInfo.compressor_page_count) * page
            cached = (UInt64(vmInfo.external_page_count) + UInt64(vmInfo.purgeable_count)) * page
            let internalPages = UInt64(vmInfo.internal_page_count)
            let purgeablePages = UInt64(vmInfo.purgeable_count)
            appMem = (internalPages > purgeablePages ? (internalPages - purgeablePages) : UInt64(vmInfo.active_count)) * page
            let accounted = wired + compressed + cached + appMem
            freeMem = totalMemoryBytes > accounted ? (totalMemoryBytes - accounted) : (UInt64(vmInfo.free_count) * page)
        }

        var swap = xsw_usage()
        var swapSize = MemoryLayout<xsw_usage>.size
        var swapUsed: UInt64 = 0
        var swapTotal: UInt64 = 0
        if sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0) == 0 {
            swapUsed = swap.xsu_used
            swapTotal = swap.xsu_total
        }

        var pressureRaw: Int32 = 1
        var pressureSize = MemoryLayout<Int32>.size
        sysctlbyname("kern.memorystatus_vm_pressure_level", &pressureRaw, &pressureSize, nil, 0)
        let pressure: MemoryPressureGrade
        if pressureRaw >= 4 {
            pressure = .critical
        } else if pressureRaw >= 2 {
            pressure = .warning
        } else {
            pressure = .normal
        }

        return MemoryBreakdown(
            totalBytes: totalMemoryBytes,
            appBytes: appMem,
            wiredBytes: wired,
            compressedBytes: compressed,
            cachedFilesBytes: cached,
            freeBytes: freeMem,
            swapUsedBytes: swapUsed,
            swapTotalBytes: swapTotal,
            pressureLevel: pressure
        )
    }

    private func readStorageMetrics() -> StorageVolumeMetrics {
        var st = statfs()
        var total: UInt64 = 0
        var strictFree: UInt64 = 0
        if statfs(storageDataPath, &st) == 0 {
            let blockSize = UInt64(st.f_bsize)
            total = UInt64(st.f_blocks) * blockSize
            strictFree = UInt64(st.f_bavail) * blockSize
        }

        let now = ContinuousClock.now
        let cachedImportant: Int64?
        let cachedTotal: UInt64?
        let cachedAvail: UInt64?
        let shouldFetch: Bool
        let fetchGeneration: UInt64

        purgeableLock.lock()
        cachedImportant = purgeableCache.importantAvailable
        cachedTotal = purgeableCache.fallbackTotalCapacity
        cachedAvail = purgeableCache.fallbackAvailableCapacity
        let isStale = purgeableCache.lastUpdated.map { $0.duration(to: now) >= purgeableCacheTTL } ?? true
        if isStale && !purgeableCache.isFetching {
            purgeableCache.isFetching = true
            shouldFetch = true
            fetchGeneration = purgeableCache.generation
        } else {
            shouldFetch = false
            fetchGeneration = purgeableCache.generation
        }
        purgeableLock.unlock()

        if shouldFetch {
            let url = homeURL
            let fetcher = volumeFetcher
            Task.detached(priority: .utility) { [weak self] in
                let result = fetcher(url)
                guard let self else { return }
                let completedAt = ContinuousClock.now
                self.purgeableLock.lock()
                if self.purgeableCache.generation == fetchGeneration {
                    self.purgeableCache.importantAvailable = result.importantAvailable
                    if let totalCap = result.totalCapacity {
                        self.purgeableCache.fallbackTotalCapacity = totalCap
                    }
                    if let availCap = result.availableCapacity {
                        self.purgeableCache.fallbackAvailableCapacity = availCap
                    }
                    self.purgeableCache.lastUpdated = completedAt
                    self.purgeableCache.isFetching = false
                }
                self.purgeableLock.unlock()
            }
        }

        if total == 0 {
            if let cachedTotal, cachedTotal > 0 {
                total = cachedTotal
                if strictFree == 0, let cachedAvail, cachedAvail > 0 {
                    strictFree = cachedAvail
                }
            } else {
                let vals = try? homeURL.resourceValues(forKeys: [
                    .volumeTotalCapacityKey,
                    .volumeAvailableCapacityKey
                ])
                if let cap = vals?.volumeTotalCapacity, cap > 0 {
                    total = UInt64(cap)
                }
                if strictFree == 0, let avail = vals?.volumeAvailableCapacity, avail > 0 {
                    strictFree = UInt64(avail)
                }
                if total > 0 {
                    purgeableLock.lock()
                    purgeableCache.fallbackTotalCapacity = total
                    if strictFree > 0 {
                        purgeableCache.fallbackAvailableCapacity = strictFree
                    }
                    purgeableLock.unlock()
                }
            }
        }

        return Self.computeStorageMetrics(
            total: total,
            strictFree: strictFree,
            importantAvailable: cachedImportant
        )
    }

    private static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buf = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buf, &size, nil, 0) == 0 else { return nil }
        return String(cString: buf)
    }

    private static func sysctlInt(_ name: String) -> Int? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return Int(value)
    }

    private static func sysctlUInt64(_ name: String) -> UInt64? {
        var value: UInt64 = 0
        var size = MemoryLayout<UInt64>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return value
    }

    private static func readBootTime() -> TimeInterval {
        var tv = timeval()
        var size = MemoryLayout<timeval>.size
        if sysctlbyname("kern.boottime", &tv, &size, nil, 0) == 0 {
            return TimeInterval(tv.tv_sec)
        }
        return Date().timeIntervalSince1970 - ProcessInfo.processInfo.systemUptime
    }
}
