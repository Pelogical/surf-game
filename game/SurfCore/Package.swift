// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "SurfCore",
    products: [
        .library(name: "SurfCore", targets: ["SurfCore"]),
        // The riding view of the approved look (pixel look v5): wave, rider rig, body, barrel and camera, drawn on the
        // CPU into a small pixel buffer. No SpriteKit, so it builds and is tested on Linux too.
        .library(name: "SurfRide", targets: ["SurfRide"]),
    ],
    targets: [
        .target(name: "SurfCore"),
        // The renderer runs every frame on the CPU: build it optimised even in Debug, or a Debug build from Xcode on the
        // phone would be several times too slow.
        .target(name: "SurfRide", dependencies: ["SurfCore"], swiftSettings: [.unsafeFlags(["-O"], .when(configuration: .debug))]),
        .testTarget(name: "SurfCoreTests", dependencies: ["SurfCore"]),
        .testTarget(name: "SurfRideTests", dependencies: ["SurfRide"]),
    ]
)
