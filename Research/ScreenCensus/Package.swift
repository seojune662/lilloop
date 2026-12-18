// swift-tools-version: 6.0
import PackageDescription

// A standalone lab. It does not link the game, its profile or its artwork,
// so it can be built while the main tree is being edited by someone else.
let package = Package(
    name: "ScreenCensus",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "census", targets: ["census"])],
    targets: [
        .target(name: "CensusKit"),
        .executableTarget(name: "census", dependencies: ["CensusKit"]),
        .testTarget(name: "CensusKitTests", dependencies: ["CensusKit"]),
    ]
)
