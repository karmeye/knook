// swift-tools-version: 6.1

import PackageDescription

let package = Package(
    name: "knook",
    platforms: [
        .macOS(.v13),
    ],
    products: [
        .library(
            name: "Core",
            targets: ["Core"]
        ),
        .executable(
            name: "knook",
            targets: ["AppShell"]
        ),
    ],
    targets: [
        .target(
            name: "Core"
        ),
        .executableTarget(
            name: "AppShell",
            dependencies: [
                "Core",
            ],
            exclude: ["Resources/Assets.xcassets"],
            resources: [.process("Resources/AppIcon.png")]
        ),
        .testTarget(
            name: "CoreTests",
            dependencies: ["Core"]
        ),
        .testTarget(
            name: "AppShellTests",
            dependencies: ["AppShell", "Core"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
