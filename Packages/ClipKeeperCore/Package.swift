// swift-tools-version: 6.0
import PackageDescription

let swift5: [SwiftSetting] = [.swiftLanguageMode(.v5)]

let package = Package(
    name: "ClipKeeperCore",
    platforms: [.macOS("15.2")],
    products: [
        .library(name: "ClipKeeperCore", targets: ["ClipKeeperCore"]),
        .executable(name: "ClipKeeperBench", targets: ["ClipKeeperBench"]),
    ],
    dependencies: [
        .package(path: "../GRDBCipher"),
    ],
    targets: [
        .target(
            name: "ClipKeeperCore",
            dependencies: [.product(name: "GRDB", package: "GRDBCipher")],
            swiftSettings: swift5
        ),
        .executableTarget(name: "MathOCRProbe", dependencies: ["ClipKeeperCore"]),
        .executableTarget(
            name: "ClipKeeperBench",
            dependencies: ["ClipKeeperCore"],
            swiftSettings: swift5
        ),
        .testTarget(
            name: "ClipKeeperCoreTests",
            dependencies: ["ClipKeeperCore"],
            resources: [.copy("Fixtures")],
            swiftSettings: swift5
        ),
    ]
)
