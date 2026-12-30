// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "RepSensorKit",
    platforms: [.iOS(.v17), .watchOS(.v10), .macOS(.v14)],
    products: [
        .library(name: "RepSensorCore", targets: ["RepSensorCore"]),
        .library(name: "RepCounting", targets: ["RepCounting"]),
        .library(name: "RepSensorCoreMotion", targets: ["RepSensorCoreMotion"]),
    ],
    targets: [
        .target(name: "RepSensorCore"),
        .target(name: "RepCounting", dependencies: ["RepSensorCore"]),
        .target(name: "RepSensorCoreMotion", dependencies: ["RepSensorCore"]),
        .testTarget(name: "RepSensorCoreTests", dependencies: ["RepSensorCore"]),
        .testTarget(name: "RepCountingTests", dependencies: ["RepCounting", "RepSensorCore"]),
    ]
)
