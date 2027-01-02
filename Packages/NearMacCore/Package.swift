// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "NearMacCore",
    platforms: [
        .macOS(.v14),
        .iOS(.v17),
    ],
    products: [
        .library(name: "NearMacCore", targets: ["NearMacCore"]),
        .executable(name: "nearmac-scenario", targets: ["NearMacScenario"]),
    ],
    targets: [
        .target(
            name: "NearMacCore",
            swiftSettings: [
                .swiftLanguageMode(.v6),
            ]
        ),
        .executableTarget(
            name: "NearMacScenario",
            dependencies: ["NearMacCore"],
            swiftSettings: [
                .swiftLanguageMode(.v6),
            ]
        ),
        .testTarget(
            name: "NearMacCoreTests",
            dependencies: ["NearMacCore"],
            swiftSettings: [
                .swiftLanguageMode(.v6),
            ]
        ),
    ]
)
