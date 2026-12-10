import Foundation
import Darwin
import AppKit

public final class ProcessMonitorService {
    public struct RunningAppInfo {
        public let localizedName: String?
        public let bundleIdentifier: String?
        public let isRegularGUI: Bool

        public init(localizedName: String?, bundleIdentifier: String?, isRegularGUI: Bool) {
            self.localizedName = localizedName
            self.bundleIdentifier = bundleIdentifier
            self.isRegularGUI = isRegularGUI
        }
    }

    public static let protectedProcessNames: Set<String> = [
        "kernel_task", "launchd", "WindowServer", "loginwindow",
        "Finder", "Dock", "SystemUIServer", "ControlCenter",
        "coreservicesd", "mds", "apsd", "distnoted", "cfprefsd",
        "UserEventAgent", "opendirectoryd", "diskarbitrationd",
        "MacMedicApp"
    ]

    private var previousCPUTimes: [Int32: (totalNs: UInt64, wallTime: TimeInterval)] = [:]
    private let selfPID: Int32 = getpid()

    public init() {}

    public static func isProtectedProcess(pid: Int32, uid: uid_t, name: String, selfPID: Int32 = getpid()) -> Bool {
        if pid <= 1 || pid == selfPID || uid == 0 {
            return true
        }
        return protectedProcessNames.contains(name)
    }

    public func sampleProcesses(runningApps: [Int32: RunningAppInfo] = [:]) -> [ProcessRecord] {
        let estimatedCount = proc_listallpids(nil, 0)
        guard estimatedCount > 0 else { return [] }

        let bufferCapacity = Int(estimatedCount) + 64
        var pids = [pid_t](repeating: 0, count: bufferCapacity)
        let bytesReturned = proc_listallpids(&pids, Int32(bufferCapacity * MemoryLayout<pid_t>.stride))
        let actualCount = Int(bytesReturned) / MemoryLayout<pid_t>.stride
        guard actualCount > 0 else { return [] }

        let now = Date().timeIntervalSince1970
        var nextCPUTimes: [Int32: (totalNs: UInt64, wallTime: TimeInterval)] = [:]
        nextCPUTimes.reserveCapacity(actualCount)

        var records: [ProcessRecord] = []
        records.reserveCapacity(actualCount)

        var pathBuffer = [CChar](repeating: 0, count: Int(MAXPATHLEN))

        for i in 0..<actualCount {
            let pid = pids[i]
            if pid <= 0 { continue }

            var taskAll = proc_taskallinfo()
            let ret = proc_pidinfo(
                pid,
                PROC_PIDTASKALLINFO,
                0,
                &taskAll,
                Int32(MemoryLayout<proc_taskallinfo>.stride)
            )
            guard ret == MemoryLayout<proc_taskallinfo>.stride else { continue }

            let rawName = extractCString(from: taskAll.pbsd.pbi_name)
            let commName = extractCString(from: taskAll.pbsd.pbi_comm)
            let baseName = !rawName.isEmpty ? rawName : commName
            if baseName.isEmpty { continue }

            let appInfo = runningApps[pid]
            let displayName = appInfo?.localizedName?.isEmpty == false ? appInfo!.localizedName! : baseName

            var execPath = ""
            let pathLen = proc_pidpath(pid, &pathBuffer, UInt32(pathBuffer.count))
            if pathLen > 0 {
                execPath = String(cString: pathBuffer)
            }

            let totalNs = taskAll.ptinfo.pti_total_user &+ taskAll.ptinfo.pti_total_system
            nextCPUTimes[pid] = (totalNs, now)

            var cpuPct = 0.0
            if let prev = previousCPUTimes[pid] {
                let dt = now - prev.wallTime
                if dt > 0.05 && totalNs >= prev.totalNs {
                    let deltaNs = Double(totalNs - prev.totalNs)
                    cpuPct = (deltaNs / (dt * 1_000_000_000.0)) * 100.0
                }
            }

            let rss = taskAll.ptinfo.pti_resident_size
            let threads = taskAll.ptinfo.pti_threadnum
            let uid = taskAll.pbsd.pbi_uid
            let ppid = Int32(taskAll.pbsd.pbi_ppid)

            let impact: SeverityLevel
            if cpuPct >= 85.0 || rss >= 3_221_225_472 {
                impact = .critical
            } else if cpuPct >= 30.0 || rss >= 1_073_741_824 {
                impact = .warning
            } else if cpuPct >= 10.0 || rss >= 536_870_912 {
                impact = .advisory
            } else {
                impact = .healthy
            }

            let protected = Self.isProtectedProcess(pid: pid, uid: uid, name: baseName, selfPID: selfPID)

            records.append(ProcessRecord(
                pid: pid,
                ppid: ppid,
                name: displayName,
                executablePath: execPath,
                bundleIdentifier: appInfo?.bundleIdentifier,
                isGUIApp: appInfo?.isRegularGUI ?? false,
                cpuPercent: cpuPct,
                residentBytes: rss,
                threadCount: threads,
                uid: uid,
                impact: impact,
                isProtectedSystemProcess: protected
            ))
        }

        previousCPUTimes = nextCPUTimes
        return records.sorted {
            if $0.residentBytes != $1.residentBytes {
                return $0.residentBytes > $1.residentBytes
            }
            return $0.cpuPercent > $1.cpuPercent
        }
    }

    public func quitProcess(_ record: ProcessRecord, force: Bool) -> Result<String, Error> {
        if record.isProtectedSystemProcess || Self.isProtectedProcess(pid: record.pid, uid: record.uid, name: record.name, selfPID: selfPID) {
            return .failure(NSError(
                domain: "MacMedic.Process",
                code: 403,
                userInfo: [NSLocalizedDescriptionKey: "\(record.name) is a protected macOS process and cannot be quit from Mac Medic."]
            ))
        }

        if let app = NSRunningApplication(processIdentifier: record.pid) {
            let ok = force ? app.forceTerminate() : app.terminate()
            if ok {
                return .success(force ? "Force-quit \(record.name)." : "Requested \(record.name) to quit.")
            }
        }

        let sig = force ? SIGKILL : SIGTERM
        if Darwin.kill(record.pid, sig) == 0 {
            return .success(force ? "Force-terminated \(record.name) (PID \(record.pid))." : "Sent quit signal to \(record.name) (PID \(record.pid)).")
        }

        let errMsg = String(cString: strerror(errno))
        return .failure(NSError(
            domain: "MacMedic.Process",
            code: Int(errno),
            userInfo: [NSLocalizedDescriptionKey: "Could not stop \(record.name): \(errMsg)"]
        ))
    }

    private func extractCString<T>(from tuple: T) -> String {
        var copy = tuple
        return withUnsafePointer(to: &copy) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: MemoryLayout<T>.size) { cStr in
                String(cString: cStr)
            }
        }
    }
}
