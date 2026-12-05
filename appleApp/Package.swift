// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ThermalCapture",
    platforms: [.macOS(.v13)],
    products: [.library(name: "ThermalCapture", targets: ["ThermalCapture"])],
    targets: [
        .target(name: "ThermalCapture"),
        .testTarget(name: "ThermalCaptureTests", dependencies: ["ThermalCapture"]),
    ]
)
