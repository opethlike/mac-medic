import Foundation
import Darwin

public final class StartupAgentsService {
    public static let disabledFolderName = "Disabled by Mac Medic"

    public init() {}

    public func scanLaunchAgents(runningProcessNamesAndPaths: Set<String> = []) -> [LaunchAgentItem] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser

        let userAgentsDir = home.appendingPathComponent("Library/LaunchAgents")
        let disabledDir = userAgentsDir.appendingPathComponent(Self.disabledFolderName)
        let sysAgentsDir = URL(fileURLWithPath: "/Library/LaunchAgents")
        let sysDaemonsDir = URL(fileURLWithPath: "/Library/LaunchDaemons")

        var results: [LaunchAgentItem] = []

        results.append(contentsOf: scanDirectory(userAgentsDir, scope: .userAgent, isEnabled: true, running: runningProcessNamesAndPaths))
        results.append(contentsOf: scanDirectory(disabledDir, scope: .userAgent, isEnabled: false, running: runningProcessNamesAndPaths))
        results.append(contentsOf: scanDirectory(sysAgentsDir, scope: .systemAgent, isEnabled: true, running: runningProcessNamesAndPaths))
        results.append(contentsOf: scanDirectory(sysDaemonsDir, scope: .systemDaemon, isEnabled: true, running: runningProcessNamesAndPaths))

        return results.sorted {
            if $0.isBrokenTarget != $1.isBrokenTarget { return $0.isBrokenTarget }
            if $0.scope.rawValue != $1.scope.rawValue { return $0.scope == .userAgent }
            return $0.label.lowercased() < $1.label.lowercased()
        }
    }

    private func scanDirectory(
        _ directory: URL,
        scope: LaunchAgentScope,
        isEnabled: Bool,
        running: Set<String>
    ) -> [LaunchAgentItem] {
        let fm = FileManager.default
        guard let contents = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
            return []
        }

        var items: [LaunchAgentItem] = []
        for url in contents where url.pathExtension.lowercased() == "plist" {
            guard let data = try? Data(contentsOf: url) else { continue }
            if let item = Self.parseLaunchAgentPlist(
                data: data,
                url: url,
                scope: scope,
                isEnabled: isEnabled,
                runningPathsAndNames: running,
                fileExistsChecker: { fm.fileExists(atPath: $0) }
            ) {
                items.append(item)
            }
        }
        return items
    }

    public static func parseLaunchAgentPlist(
        data: Data,
        url: URL,
        scope: LaunchAgentScope,
        isEnabled: Bool,
        runningPathsAndNames: Set<String>,
        fileExistsChecker: (String) -> Bool
    ) -> LaunchAgentItem? {
        guard let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            return nil
        }
        let label = (dict["Label"] as? String) ?? url.deletingPathExtension().lastPathComponent
        if label.lowercased().hasPrefix("com.apple.") {
            return nil
        }

        let program: String?
        if let p = dict["Program"] as? String, !p.isEmpty {
            program = p
        } else if let args = dict["ProgramArguments"] as? [String], let first = args.first, !first.isEmpty {
            program = first
        } else {
            program = nil
        }

        let runAtLoad = (dict["RunAtLoad"] as? Bool) ?? false
        let keepAlive: Bool
        if let kaBool = dict["KeepAlive"] as? Bool {
            keepAlive = kaBool
        } else if let kaDict = dict["KeepAlive"] as? [String: Any] {
            keepAlive = !kaDict.isEmpty
        } else {
            keepAlive = false
        }

        let isBroken: Bool
        if let program, program.hasPrefix("/") {
            isBroken = !fileExistsChecker(program)
        } else {
            isBroken = false
        }

        let binaryName = program.map { URL(fileURLWithPath: $0).lastPathComponent.lowercased() } ?? ""
        let isRunning = isEnabled && (
            (program != nil && runningPathsAndNames.contains(program!.lowercased()))
            || (!binaryName.isEmpty && runningPathsAndNames.contains(binaryName))
        )

        let vendor = friendlyVendorName(from: label)

        return LaunchAgentItem(
            label: label,
            plistURL: url,
            scope: scope,
            programPath: program,
            runAtLoad: runAtLoad,
            keepAlive: keepAlive,
            isEnabled: isEnabled,
            isRunningNow: isRunning,
            isBrokenTarget: isBroken,
            vendorName: vendor
        )
    }

    public func setUserAgentEnabled(_ item: LaunchAgentItem, enabled: Bool) throws -> URL {
        guard item.scope == .userAgent else {
            throw NSError(
                domain: "MacMedic.Startup",
                code: 403,
                userInfo: [NSLocalizedDescriptionKey: "Only user LaunchAgents in ~/Library/LaunchAgents can be toggled without administrator privileges."]
            )
        }

        let fm = FileManager.default
        let agentsDir = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents")
        let disabledDir = agentsDir.appendingPathComponent(Self.disabledFolderName)
        let uid = getuid()

        if !enabled {
            try fm.createDirectory(at: disabledDir, withIntermediateDirectories: true)
            runLaunchctl(arguments: ["bootout", "gui/\(uid)", item.plistURL.path])
            let dest = disabledDir.appendingPathComponent(item.plistURL.lastPathComponent)
            if fm.fileExists(atPath: dest.path) {
                try fm.trashItem(at: dest, resultingItemURL: nil)
            }
            try fm.moveItem(at: item.plistURL, to: dest)
            return dest
        } else {
            let dest = agentsDir.appendingPathComponent(item.plistURL.lastPathComponent)
            if fm.fileExists(atPath: dest.path) {
                try fm.trashItem(at: dest, resultingItemURL: nil)
            }
            try fm.moveItem(at: item.plistURL, to: dest)
            runLaunchctl(arguments: ["bootstrap", "gui/\(uid)", dest.path])
            return dest
        }
    }

    private func runLaunchctl(arguments: [String]) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        proc.arguments = arguments
        proc.standardOutput = Pipe()
        proc.standardError = Pipe()
        try? proc.run()
        proc.waitUntilExit()
    }

    private static func friendlyVendorName(from label: String) -> String {
        let parts = label.split(separator: ".").map(String.init)
        if parts.count >= 2 && ["com", "org", "io", "net", "dev", "app", "co"].contains(parts[0].lowercased()) {
            return parts[1].prefix(1).uppercased() + parts[1].dropFirst()
        }
        return parts.first ?? label
    }
}
