// swift-tools-version:5.9
// The meta game: levels, stat ranks, coins, the inventory and the quiver. Foundation only, no graphics, so it builds
// and tests on Linux (the surf-meta GitHub workflow) as well as in the app.
import PackageDescription

let package = Package(
    name: "SurfMeta",
    // Matches the app (project.yml deploymentTarget iOS 16). Without it SwiftPM assumes iOS 12 and the device build
    // rejects async/await. Ignored on Linux.
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "SurfMeta", targets: ["SurfMeta"])],
    targets: [
        .target(name: "SurfMeta"),
        // Pacing report: swift run --package-path game/SurfMeta ProgressionSim
        .executableTarget(name: "ProgressionSim", dependencies: ["SurfMeta"]),
        .testTarget(name: "SurfMetaTests", dependencies: ["SurfMeta"]),
    ]
)
