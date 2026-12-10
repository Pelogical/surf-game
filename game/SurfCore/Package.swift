// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "SurfCore",
    // Matches the app (project.yml deploymentTarget iOS 16). Without it SwiftPM assumes iOS 12 and the device build
    // rejects async/await. Ignored on Linux.
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [
        .library(name: "SurfCore", targets: ["SurfCore"]),
        // The riding view of the approved look (pixel look v5): wave, rider rig, body, barrel and camera, drawn on the
        // CPU into a small pixel buffer. No SpriteKit, so it builds and is tested on Linux too.
        .library(name: "SurfRide", targets: ["SurfRide"]),
        // EXPERIMENTAL (WS05 graphics evaluation): a Metal renderer for the same riding frame. Empty on Linux. Nothing in
        // the game uses it unless launched with -gpuRidingView.
        .library(name: "SurfGPU", targets: ["SurfGPU"]),
        .executable(name: "SurfGPUBench", targets: ["SurfGPUBench"]),
    ],
    targets: [
        .target(name: "SurfCore"),
        // The renderer runs every frame on the CPU: build it optimised even in Debug, or a Debug build from Xcode on the
        // phone would be several times too slow.
        .target(name: "SurfRide", dependencies: ["SurfCore"], swiftSettings: [.unsafeFlags(["-O"], .when(configuration: .debug))]),
        .target(name: "SurfGPU", dependencies: ["SurfCore", "SurfRide"], swiftSettings: [.unsafeFlags(["-O"], .when(configuration: .debug))]),
        .executableTarget(name: "SurfGPUBench", dependencies: ["SurfCore", "SurfRide", "SurfGPU"]),
        .testTarget(name: "SurfCoreTests", dependencies: ["SurfCore"]),
        .testTarget(name: "SurfRideTests", dependencies: ["SurfRide"]),
    ]
)
