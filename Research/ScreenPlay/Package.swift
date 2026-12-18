// swift-tools-version: 6.0
import PackageDescription

// Link the existing rig, shader and game types. The lab has no dependency
// on the main executable, player profile, archives, or activity monitor.
let package = Package(
    name: "ScreenPlay",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "ScreenPlay", targets: ["ScreenPlay"])],
    targets: [
        .target(name: "LoopCore"),
        .target(
            name: "LoopArt", dependencies: ["LoopCore"],
            exclude: ["Media", "PersonalPortrait.swift"], resources: [.copy("Studio.metal")]),
        .target(name: "PlayKit", dependencies: ["LoopCore", "LoopArt"]),
        .executableTarget(name: "ScreenPlay", dependencies: ["PlayKit", "LoopCore", "LoopArt"]),
        .testTarget(name: "PlayKitTests", dependencies: ["PlayKit", "LoopCore", "LoopArt"]),
    ]
)
