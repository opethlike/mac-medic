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

    public func sample(includePorts: Bool = true) -> NetworkSnapshot {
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

        let ports = includePorts ? scanListeningTCPPorts() : []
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

    public func scanListeningTCPPorts() -> [ListeningPortItem] {
        let est = proc_listallpids(nil, 0)
        guard est > 0 else { return [] }
        let cap = Int(est) + 64
        var pids = [pid_t](repeating: 0, count: cap)
        let bytes = proc_listallpids(&pids, Int32(cap * MemoryLayout<pid_t>.stride))
        let count = Int(bytes) / MemoryLayout<pid_t>.stride
        guard count > 0 else { return [] }

        var seen: Set<String> = []
        var items: [ListeningPortItem] = []
        var pathBuf = [CChar](repeating: 0, count: Int(MAXPATHLEN))

        for i in 0..<count {
            let pid = pids[i]
            if pid <= 0 { continue }

            let fdBufSize = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
            guard fdBufSize > 0 else { continue }
            let fdCount = Int(fdBufSize) / MemoryLayout<proc_fdinfo>.stride
            var fds = [proc_fdinfo](repeating: proc_fdinfo(), count: fdCount)
            let actualBytes = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &fds, fdBufSize)
            let actualFDs = Int(actualBytes) / MemoryLayout<proc_fdinfo>.stride
            guard actualFDs > 0 else { continue }

            var cachedName: String?
            var cachedPath: String?

            for f in 0..<actualFDs {
                let fd = fds[f]
                guard fd.proc_fdtype == PROX_FDTYPE_SOCKET else { continue }

                var sockInfo = socket_fdinfo()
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

                let bindAddr = extractBindAddress(ini: tcp.tcpsi_ini)
                let key = "\(pid):\(port):\(bindAddr)"
                if seen.contains(key) { continue }
                seen.insert(key)

                if cachedName == nil {
                    let pLen = proc_pidpath(pid, &pathBuf, UInt32(pathBuf.count))
                    let pStr = pLen > 0 ? String(cString: pathBuf) : ""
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

    private func extractBindAddress(ini: in_sockinfo) -> String {
        let copy = ini
        if (copy.insi_vflag & UInt8(INI_IPV6)) != 0 {
            var addr6 = copy.insi_laddr.ina_6
            var buf = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
            if inet_ntop(AF_INET6, &addr6, &buf, socklen_t(INET6_ADDRSTRLEN)) != nil {
                let s = String(cString: buf)
                return s == "::" ? "::" : s
            }
            return "::1"
        } else {
            var addr4 = copy.insi_laddr.ina_46.i46a_addr4
            var buf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            if inet_ntop(AF_INET, &addr4, &buf, socklen_t(INET_ADDRSTRLEN)) != nil {
                return String(cString: buf)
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
