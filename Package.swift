// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LilLoop",
    defaultLocalization: "ko",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "LilLoop", targets: ["LilLoop"])],
    targets: [
        .target(name: "LoopCore"),
        .target(name: "LoopArt", dependencies: ["LoopCore"], path: "Artwork", resources: [.copy("Media"), .copy("Studio.metal"), .copy("Kinetic.metal")]),
        // The screen census: every drawn side, rule and line of writing in a
        // window, measured without a model. The lab keeps its own package
        // and tests; the game compiles the same sources.
        .target(name: "CensusKit", path: "Research/ScreenCensus/Sources/CensusKit"),
        .target(name: "LoopCensus", dependencies: ["LoopCore", "CensusKit"]),
        .executableTarget(name: "LilLoop", dependencies: ["LoopCore", "LoopArt", "LoopCensus", "CensusKit"]),
        .testTarget(name: "LoopCoreTests", dependencies: ["LoopCore", "LoopArt"]),
        .testTarget(name: "LoopCensusTests", dependencies: ["LoopCensus", "LoopCore", "CensusKit"]),
    ]
)
