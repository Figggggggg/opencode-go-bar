// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "OpenCodeGoBar",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "OpenCodeGoBar", targets: ["OpenCodeGoBar"]),
        .library(name: "OpenCodeGoCore", targets: ["OpenCodeGoCore"]),
        .executable(name: "OpenCodeGoBarSelfTest", targets: ["OpenCodeGoBarSelfTest"])
    ],
    targets: [
        .target(
            name: "OpenCodeGoCore",
            linkerSettings: [
                .linkedLibrary("sqlite3")
            ]
        ),
        .executableTarget(
            name: "OpenCodeGoBar",
            dependencies: ["OpenCodeGoCore"],
            linkerSettings: [
                .linkedFramework("ServiceManagement")
            ]
        ),
        // XCTest is not shipped with the Command Line Tools, so the checks run as a
        // normal executable instead of a `swift test` target.
        .executableTarget(
            name: "OpenCodeGoBarSelfTest",
            dependencies: ["OpenCodeGoCore"],
            linkerSettings: [
                .linkedLibrary("sqlite3")
            ]
        )
    ]
)
