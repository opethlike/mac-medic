// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "MacMedic",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "MacMedicCore", targets: ["MacMedicCore"]),
        .executable(name: "MacMedicApp", targets: ["MacMedicApp"]),
        .executable(name: "MacMedicVerify", targets: ["MacMedicVerify"])
    ],
    targets: [
        .target(
            name: "MacMedicCore",
            path: "Sources/MacMedicCore",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("AppKit")
            ]
        ),
        .executableTarget(
            name: "MacMedicApp",
            dependencies: ["MacMedicCore"],
            path: "Sources/MacMedicApp",
            linkerSettings: [
                .linkedFramework("SwiftUI"),
                .linkedFramework("Charts"),
                .linkedFramework("AppKit")
            ]
        ),
        .executableTarget(
            name: "MacMedicVerify",
            dependencies: ["MacMedicCore"],
            path: "Sources/MacMedicVerify"
        )
    ]
)
