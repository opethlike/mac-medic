import SwiftUI
import AppKit
import MacMedicCore

@main
struct MacMedicEntry {
    static func main() {
        let args = CommandLine.arguments
        if let idx = args.firstIndex(of: "--render-snapshots"), idx + 1 < args.count {
            let outputDir = args[idx + 1]
            MainActor.assumeIsolated {
                SnapshotExporter.exportAll(to: outputDir)
            }
            exit(0)
        }
        if let idx = args.firstIndex(of: "--qa-snapshots"), idx + 1 < args.count {
            let outputDir = args[idx + 1]
            MainActor.assumeIsolated {
                SnapshotExporter.exportQA(to: outputDir)
            }
            exit(0)
        }
        MacMedicSwiftUIApp.main()
    }
}

struct MacMedicSwiftUIApp: App {
    @State private var store = MedicStore(autoStart: true)
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        Window("Mac Medic", id: "main") {
            RootSplitView(store: store, navigation: store.navigation)
                .frame(minWidth: 1020, minHeight: 680)
                .tint(MedicTheme.emerald)
        }
        .defaultSize(width: 1220, height: 800)
        .windowToolbarStyle(.unified)
        .commands {
            CommandMenu("Care & Diagnostics") {
                ForEach(MedicSection.allCases) { section in
                    Button(section.title) {
                        store.navigation.selectedSection = section
                    }
                    .keyboardShortcut(KeyEquivalent(section.shortcutKey), modifiers: .command)
                }
                Divider()
                Button("Run Full Checkup") {
                    Task { await store.runFullCheckup() }
                }
                .keyboardShortcut("r", modifiers: .command)
            }
        }

        MenuBarExtra("Mac Medic", systemImage: "cross.case.fill") {
            MenuBarPulseView(telemetry: store.telemetry, navigation: store.navigation) {
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
            }
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
enum SnapshotExporter {
    static func exportAll(to outputDirectory: String) {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)

        let dirURL = URL(fileURLWithPath: outputDirectory, isDirectory: true)
        try? FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)

        let store = MedicStore.makeSnapshotPreviewStore()

        let shots: [(filename: String, section: MedicSection, storageMode: StorageVisualMode?, appsTab: Int)] = [
            ("01-checkup-rx.png", .checkup, nil, 0),
            ("02a-storage-treemap.png", .storage, .treemap, 0),
            ("02b-storage-sunburst.png", .storage, .sunburst, 0),
            ("02c-storage-categories.png", .storage, .categories, 0),
            ("02d-storage-large-files.png", .storage, .largeFiles, 0),
            ("03-system-processes.png", .processes, nil, 0),
            ("04-apps-and-leftovers.png", .applications, nil, 0),
            ("04b-app-uninstaller-leftovers.png", .applications, nil, 1),
            ("05-junk-cleanup-rx.png", .cleanup, nil, 0),
            ("06-startup-agents.png", .startup, nil, 0),
            ("07-hardware-battery-network.png", .hardwareNetwork, nil, 0)
        ]

        for shot in shots {
            store.navigation.selectedSection = shot.section
            if let mode = shot.storageMode {
                store.storage.storageVisualMode = mode
            }
            store.applications.appsTabIndex = shot.appsTab

            let view = SnapshotShellView(store: store)
                .frame(width: 1440, height: 900)
                .preferredColorScheme(.dark)
                .tint(MedicTheme.emerald)

            saveHostedPNG(view: view, size: NSSize(width: 1440, height: 900), to: dirURL.appendingPathComponent(shot.filename))
        }

        // Tightly fitted dark-mode MenuBarPulseView capture with zero white border
        let pulseCard = MenuBarPulseView(telemetry: store.telemetry, navigation: store.navigation, onOpenMainWindow: {})
            .clipShape(RoundedRectangle(cornerRadius: MedicTheme.radiusLG, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: MedicTheme.radiusLG, style: .continuous)
                    .strokeBorder(MedicTheme.specularTop, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.45), radius: 16, y: 8)
            .padding(16)
            .background(MedicTheme.canvasBG)
            .preferredColorScheme(.dark)
            .tint(MedicTheme.emerald)

        let probeHost = NSHostingView(rootView: pulseCard)
        probeHost.appearance = NSAppearance(named: .darkAqua)
        let fitted = probeHost.fittingSize
        let pulseSize = NSSize(width: max(364, ceil(fitted.width)), height: max(400, ceil(fitted.height)))

        saveHostedPNG(
            view: pulseCard.frame(width: pulseSize.width, height: pulseSize.height),
            size: pulseSize,
            appearanceName: .darkAqua,
            to: dirURL.appendingPathComponent("08-menubar-pulse.png")
        )
        print("Exported \(shots.count + 1) Retina PNG snapshots to \(outputDirectory)")
    }

    static func exportQA(to outputDirectory: String) {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)

        let dirURL = URL(fileURLWithPath: outputDirectory, isDirectory: true)
        try? FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)

        let store = MedicStore.makeSnapshotPreviewStore()

        // 1. Light Mode verification (1440x900)
        let lightShots: [(String, MedicSection, StorageVisualMode?)] = [
            ("light-01-checkup.png", .checkup, nil),
            ("light-04-uninstaller.png", .applications, nil),
            ("light-07-hardware.png", .hardwareNetwork, nil)
        ]
        for shot in lightShots {
            store.navigation.selectedSection = shot.1
            if let mode = shot.2 { store.storage.storageVisualMode = mode }
            store.applications.appsTabIndex = 0
            let view = SnapshotShellView(store: store)
                .frame(width: 1440, height: 900)
                .preferredColorScheme(.light)
                .tint(MedicTheme.emerald)
            saveHostedPNG(view: view, size: NSSize(width: 1440, height: 900), appearanceName: .aqua, to: dirURL.appendingPathComponent(shot.0))
        }

        // Light Mode MenuBarPulse
        let lightPulse = MenuBarPulseView(telemetry: store.telemetry, navigation: store.navigation, onOpenMainWindow: {})
            .clipShape(RoundedRectangle(cornerRadius: MedicTheme.radiusLG, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: MedicTheme.radiusLG, style: .continuous).strokeBorder(MedicTheme.hairline, lineWidth: 1))
            .padding(16)
            .background(MedicTheme.canvasBG)
            .preferredColorScheme(.light)
            .tint(MedicTheme.emerald)
        saveHostedPNG(view: lightPulse.frame(width: 364, height: 420), size: NSSize(width: 364, height: 420), appearanceName: .aqua, to: dirURL.appendingPathComponent("light-08-menubar.png"))

        // 2. Compact minimum window verification (1020x680 Dark Mode)
        let compactShots: [(String, MedicSection, StorageVisualMode?)] = [
            ("compact-01-checkup.png", .checkup, nil),
            ("compact-02a-treemap.png", .storage, .treemap),
            ("compact-04-uninstaller.png", .applications, nil),
            ("compact-07-hardware.png", .hardwareNetwork, nil)
        ]
        for shot in compactShots {
            store.navigation.selectedSection = shot.1
            if let mode = shot.2 { store.storage.storageVisualMode = mode }
            store.applications.appsTabIndex = 0
            let view = SnapshotShellView(store: store)
                .frame(width: 1020, height: 680)
                .preferredColorScheme(.dark)
                .tint(MedicTheme.emerald)
            saveHostedPNG(view: view, size: NSSize(width: 1020, height: 680), appearanceName: .darkAqua, to: dirURL.appendingPathComponent(shot.0))
        }

        // Also refresh Dark Mode MenuBarPulse to verify SeverityPill & Top Memory App truncation fix
        let darkPulse = MenuBarPulseView(telemetry: store.telemetry, navigation: store.navigation, onOpenMainWindow: {})
            .clipShape(RoundedRectangle(cornerRadius: MedicTheme.radiusLG, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: MedicTheme.radiusLG, style: .continuous).strokeBorder(MedicTheme.specularTop, lineWidth: 1))
            .padding(16)
            .background(MedicTheme.canvasBG)
            .preferredColorScheme(.dark)
            .tint(MedicTheme.emerald)
        saveHostedPNG(view: darkPulse.frame(width: 364, height: 420), size: NSSize(width: 364, height: 420), appearanceName: .darkAqua, to: dirURL.appendingPathComponent("dark-08-menubar.png"))

        print("Exported 9 QA Light + Compact Retina PNG snapshots to \(outputDirectory)")
    }

    private static func saveHostedPNG<V: View>(
        view: V,
        size: NSSize,
        appearanceName: NSAppearance.Name = .darkAqua,
        to url: URL
    ) {
        let appearance = NSAppearance(named: appearanceName)
        let isDark = (appearanceName == .darkAqua)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = appearance
        window.backgroundColor = isDark
            ? NSColor(red: 0.043, green: 0.055, blue: 0.078, alpha: 1.0)
            : NSColor(red: 0.962, green: 0.958, blue: 0.950, alpha: 1.0)

        let hosting = NSHostingView(rootView: view)
        hosting.appearance = appearance
        hosting.frame = NSRect(origin: .zero, size: size)
        window.contentView = hosting

        NSAppearance.currentDrawing()
        appearance?.performAsCurrentDrawingAppearance {
            hosting.layoutSubtreeIfNeeded()
            hosting.displayIfNeeded()
        }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.04))

        let scale = 2
        let pixW = Int(size.width) * scale
        let pixH = Int(size.height) * scale
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixW,
            pixelsHigh: pixH,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .calibratedRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            fputs("Warning: could not create bitmap rep for \(url.lastPathComponent)\n", stderr)
            return
        }
        rep.size = size

        appearance?.performAsCurrentDrawingAppearance {
            hosting.cacheDisplay(in: hosting.bounds, to: rep)
        }
        guard let pngData = rep.representation(using: .png, properties: [:]) else { return }
        try? pngData.write(to: url, options: .atomic)
    }
}
