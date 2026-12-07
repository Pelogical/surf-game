// swift-tools-version:5.9
// The meta game: levels, stat ranks, coins, the inventory and the quiver. Foundation only, no graphics, so it builds
// and tests on Linux (the surf-meta GitHub workflow) as well as in the app.
import PackageDescription

let package = Package(
    name: "SurfMeta",
    products: [.library(name: "SurfMeta", targets: ["SurfMeta"])],
    targets: [
        .target(name: "SurfMeta"),
        .testTarget(name: "SurfMetaTests", dependencies: ["SurfMeta"]),
    ]
)
