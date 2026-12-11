// swift-tools-version:6.0
// FPV Latency: measures the glass-to-glass latency of a video link from a high-frame-rate recording of a flashing
// source and the display under test, side by side. The analysis lives here (testable with `swift test` on a Mac);
// the iPhone app that records and analyses is `App/` (project.yml). See README.md.
import PackageDescription

let package = Package(
    name: "FPVLatency",
    platforms: [.macOS(.v15), .iOS(.v17)],
    products: [
        .library(name: "LatencyCore", targets: ["LatencyCore"]),
        .executable(name: "latency-cli", targets: ["latency-cli"]),
    ],
    targets: [
        .target(name: "LatencyCore"),
        .executableTarget(name: "latency-cli", dependencies: ["LatencyCore"]),
        .testTarget(name: "LatencyCoreTests", dependencies: ["LatencyCore"]),
    ],
    swiftLanguageModes: [.v5]
)
