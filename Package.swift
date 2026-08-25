// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "MDTSLauncher",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(name: "MDTSLauncherCore", targets: ["MDTSLauncherCore"])
    ],
    targets: [
        .target(name: "MDTSLauncherCore"),
        .testTarget(
            name: "MDTSLauncherCoreTests",
            dependencies: ["MDTSLauncherCore"]
        )
    ]
)
