// swift-tools-version: 6.0

import PackageDescription

let coreTarget = Target.target(
    name: "LinuxTerminalCore",
    path: "Sources/LinuxTerminalCore"
)

let coreTestsTarget = Target.testTarget(
    name: "LinuxTerminalCoreTests",
    dependencies: ["LinuxTerminalCore"],
    path: "Tests/LinuxTerminalCoreTests"
)

#if os(Linux)
let package = Package(
    name: "LinuxTerminal",
    products: [
        .library(name: "LinuxTerminalCore", targets: ["LinuxTerminalCore"]),
    ],
    targets: [
        coreTarget,
        coreTestsTarget,
    ]
)
#else
let package = Package(
    name: "LinuxTerminal",
    platforms: [
        .iOS("27.0"),
    ],
    products: [
        .library(name: "LinuxTerminal", targets: ["LinuxTerminal"]),
    ],
    targets: [
        coreTarget,
        .target(
            name: "LinuxTerminal",
            dependencies: ["LinuxTerminalCore"],
            path: "Sources/LinuxTerminal",
            resources: [
                .copy("Resources/Engine"),
                .copy("Resources/PrivacyInfo.xcprivacy"),
                .copy("Resources/Licenses"),
            ]
        ),
        coreTestsTarget,
    ]
)
#endif
