import Foundation
import Darwin

public final class NetworkMonitorService {
    private var previousSample: (inBytes: UInt64, outBytes: UInt64, timestamp: TimeInterval)?
    private var sessionStartIn: UInt64?
    private var sessionStartOut: UInt64?
    private var lastDNSLatencyMs: Double?
    private var lastHTTPSLatencyMs: Double?
    private var lastOnline: Bool = false

    public init() {}

    public func sample(includePorts: Bool = true, processes: [ProcessRecord]? = nil) -> NetworkSnapshot {
        let counters = readInterfaceCounters()
        let now = Date().timeIntervalSince1970

        if sessionStartIn == nil {
            sessionStartIn = counters.inBytes
            sessionStartOut = counters.outBytes
        }

        var downRate = 0.0
        var upRate = 0.0
        if let prev = previousSample {
            let dt = now - prev.timestamp
            if dt > 0.1 {
                if counters.inBytes >= prev.inBytes {
                    downRate = Double(counters.inBytes - prev.inBytes) / dt
                }
                if counters.outBytes >= prev.outBytes {
                    upRate = Double(counters.outBytes - prev.outBytes) / dt
                }
            }
        }
        previousSample = (counters.inBytes, counters.outBytes, now)

        let ports = includePorts ? scanListeningTCPPorts(processes: processes) : []
        let sessionIn = counters.inBytes >= (sessionStartIn ?? 0) ? (counters.inBytes - (sessionStartIn ?? 0)) : 0
        let sessionOut = counters.outBytes >= (sessionStartOut ?? 0) ? (counters.outBytes - (sessionStartOut ?? 0)) : 0

        return NetworkSnapshot(
            downloadBytesPerSec: downRate,
            uploadBytesPerSec: upRate,
            totalSessionInBytes: sessionIn,
            totalSessionOutBytes: sessionOut,
            primaryIP: counters.primaryIP,
            dnsLatencyMs: lastDNSLatencyMs,
            httpsLatencyMs: lastHTTPSLatencyMs,
            isOnline: lastOnline || counters.primaryIP != "—",
            listeningPorts: ports
        )
    }

    public func runConnectivityPulse() async -> (online: Bool, dnsMs: Double?, httpsMs: Double?) {
        let dnsStart = Date()
        var hints = addrinfo()
        hints.ai_family = AF_UNSPEC
        hints.ai_socktype = SOCK_STREAM
        var res: UnsafeMutablePointer<addrinfo>?
        let gai = getaddrinfo("captive.apple.com", "443", &hints, &res)
        let dnsElapsed: Double?
        if gai == 0 {
            dnsElapsed = Date().timeIntervalSince(dnsStart) * 1000.0
            if let res { freeaddrinfo(res) }
        } else {
            dnsElapsed = nil
        }

        var httpsElapsed: Double?
        var online = false
        if let url = URL(string: "https://captive.apple.com/hotspot-detect.html") {
            var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 4.0)
            req.httpMethod = "HEAD"
            let httpStart = Date()
            do {
                let (_, response) = try await URLSession.shared.data(for: req)
                if let http = response as? HTTPURLResponse, (200...399).contains(http.statusCode) {
                    httpsElapsed = Date().timeIntervalSince(httpStart) * 1000.0
                    online = true
                }
            } catch {
                online = false
            }
        }

        lastDNSLatencyMs = dnsElapsed
        lastHTTPSLatencyMs = httpsElapsed
        lastOnline = online
        return (online, dnsElapsed, httpsElapsed)
    }

    public func scanListeningTCPPorts(processes: [ProcessRecord]? = nil) -> [ListeningPortItem] {
        let currentUID = geteuid()
        let isRoot = (currentUID == 0)

        let targets: [(pid: pid_t, executablePath: String)]
        if let processes {
            targets = processes.compactMap { record in
                guard record.pid > 0 else { return nil }
                if !isRoot && record.uid != currentUID { return nil }
                return (pid: record.pid, executablePath: record.executablePath)
            }
        } else {
            let pids = enumeratePIDs(isRoot: isRoot, currentUID: currentUID)
            targets = pids.compactMap { pid in
                guard pid > 0 else { return nil }
                return (pid: pid, executablePath: "")
            }
        }
        guard !targets.isEmpty else { return [] }

        var seen: Set<String> = []
        var items: [ListeningPortItem] = []
        var pathBuf = [CChar](repeating: 0, count: Int(MAXPATHLEN))

        let fdStride = MemoryLayout<proc_fdinfo>.stride
        var fdBuffer = [proc_fdinfo](repeating: proc_fdinfo(), count: 256)
        var sockInfo = socket_fdinfo()
        var ipv4Buf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
        var ipv6Buf = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))

        for target in targets {
            let pid = target.pid

            var bufferBytes = Int32(fdBuffer.count * fdStride)
            var actualBytes = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &fdBuffer, bufferBytes)
            guard actualBytes > 0 else { continue }

            if actualBytes >= bufferBytes {
                let neededBytes = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
                guard neededBytes > 0 else { continue }
                let neededCount = (Int(neededBytes) / fdStride) + 64
                if neededCount > fdBuffer.count {
                    fdBuffer = [proc_fdinfo](repeating: proc_fdinfo(), count: neededCount)
                }
                bufferBytes = Int32(fdBuffer.count * fdStride)
                actualBytes = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &fdBuffer, bufferBytes)
                guard actualBytes > 0 else { continue }
            }

            let actualFDs = min(Int(actualBytes) / fdStride, fdBuffer.count)
            guard actualFDs > 0 else { continue }

            var cachedName: String?
            var cachedPath: String?

            for f in 0..<actualFDs {
                let fd = fdBuffer[f]
                guard fd.proc_fdtype == PROX_FDTYPE_SOCKET else { continue }

                let sRet = proc_pidfdinfo(
                    pid,
                    fd.proc_fd,
                    PROC_PIDFDSOCKETINFO,
                    &sockInfo,
                    Int32(MemoryLayout<socket_fdinfo>.stride)
                )
                guard sRet == MemoryLayout<socket_fdinfo>.stride else { continue }
                guard sockInfo.psi.soi_kind == SOCKINFO_TCP else { continue }

                let tcp = sockInfo.psi.soi_proto.pri_tcp
                guard tcp.tcpsi_state == TSI_S_LISTEN else { continue }

                let port = Int(UInt16(bigEndian: UInt16(truncatingIfNeeded: tcp.tcpsi_ini.insi_lport)))
                guard port > 0 else { continue }

                let bindAddr = extractBindAddress(ini: tcp.tcpsi_ini, ipv4Buf: &ipv4Buf, ipv6Buf: &ipv6Buf)
                let key = "\(pid):\(port):\(bindAddr)"
                if seen.contains(key) { continue }
                seen.insert(key)

                if cachedName == nil {
                    let pStr: String
                    if !target.executablePath.isEmpty {
                        pStr = target.executablePath
                    } else {
                        let pLen = proc_pidpath(pid, &pathBuf, UInt32(pathBuf.count))
                        pStr = pLen > 0 ? String(cString: pathBuf) : ""
                    }
                    cachedPath = pStr
                    cachedName = pStr.isEmpty ? "PID \(pid)" : URL(fileURLWithPath: pStr).lastPathComponent
                }

                let exposed = (bindAddr == "0.0.0.0" || bindAddr == "::" || bindAddr == "*")
                items.append(ListeningPortItem(
                    port: port,
                    bindAddress: bindAddr,
                    isExposedExternally: exposed,
                    pid: pid,
                    processName: cachedName ?? "PID \(pid)",
                    executablePath: cachedPath ?? ""
                ))
            }
        }

        return items.sorted {
            if $0.port != $1.port { return $0.port < $1.port }
            return $0.processName < $1.processName
        }
    }

    private func enumeratePIDs(isRoot: Bool, currentUID: uid_t) -> [pid_t] {
        if isRoot {
            let est = proc_listallpids(nil, 0)
            guard est > 0 else { return [] }
            let cap = Int(est) + 64
            var pids = [pid_t](repeating: 0, count: cap)
            let returnedCount = proc_listallpids(&pids, Int32(cap * MemoryLayout<pid_t>.stride))
            guard returnedCount > 0 else { return [] }
            let count = min(Int(returnedCount), pids.count)
            guard count > 0 else { return [] }
            return Array(pids.prefix(count))
        } else {
            let estBytes = proc_listpids(UInt32(PROC_UID_ONLY), currentUID, nil, 0)
            guard estBytes > 0 else { return [] }
            let cap = (Int(estBytes) / MemoryLayout<pid_t>.stride) + 64
            var pids = [pid_t](repeating: 0, count: cap)
            let bytes = proc_listpids(UInt32(PROC_UID_ONLY), currentUID, &pids, Int32(cap * MemoryLayout<pid_t>.stride))
            guard bytes > 0 else { return [] }
            let count = min(Int(bytes) / MemoryLayout<pid_t>.stride, pids.count)
            guard count > 0 else { return [] }
            return Array(pids.prefix(count))
        }
    }

    private func extractBindAddress(
        ini: in_sockinfo,
        ipv4Buf: inout [CChar],
        ipv6Buf: inout [CChar]
    ) -> String {
        let copy = ini
        if (copy.insi_vflag & UInt8(INI_IPV6)) != 0 {
            var addr6 = copy.insi_laddr.ina_6
            if inet_ntop(AF_INET6, &addr6, &ipv6Buf, socklen_t(ipv6Buf.count)) != nil {
                let s = String(cString: ipv6Buf)
                return s == "::" ? "::" : s
            }
            return "::1"
        } else {
            var addr4 = copy.insi_laddr.ina_46.i46a_addr4
            if inet_ntop(AF_INET, &addr4, &ipv4Buf, socklen_t(ipv4Buf.count)) != nil {
                return String(cString: ipv4Buf)
            }
            return "127.0.0.1"
        }
    }

    private func readInterfaceCounters() -> (inBytes: UInt64, outBytes: UInt64, primaryIP: String) {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else {
            return (0, 0, "—")
        }
        defer { freeifaddrs(ifaddr) }

        var totalIn: UInt64 = 0
        var totalOut: UInt64 = 0
        var primaryIP = "—"

        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let cur = ptr {
            let name = String(cString: cur.pointee.ifa_name)
            if let addr = cur.pointee.ifa_addr {
                let family = Int32(addr.pointee.sa_family)
                if family == AF_LINK, name.hasPrefix("en"),
                   let data = cur.pointee.ifa_data?.assumingMemoryBound(to: if_data.self) {
                    totalIn &+= UInt64(data.pointee.ifi_ibytes)
                    totalOut &+= UInt64(data.pointee.ifi_obytes)
                } else if family == AF_INET, (name == "en0" || name == "en1" || primaryIP == "—"), name.hasPrefix("en") {
                    var sin = addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
                    var buf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                    if inet_ntop(AF_INET, &sin, &buf, socklen_t(INET_ADDRSTRLEN)) != nil {
                        let ip = String(cString: buf)
                        if !ip.hasPrefix("169.254.") {
                            primaryIP = ip
                        }
                    }
                }
            }
            ptr = cur.pointee.ifa_next
        }

        return (totalIn, totalOut, primaryIP)
    }
}
