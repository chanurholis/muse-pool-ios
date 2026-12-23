// swift-tools-version:5.8
import PackageDescription

let package = Package(
    name: "MusePoolCore",
    platforms: [.iOS("17.0"), .macOS("13.0")],
    products: [
        .library(name: "MusePoolCore", targets: ["MusePoolCore"]),
    ],
    targets: [
        .target(name: "MusePoolCore"),
        // Assertion-based checks runnable with plain Command Line Tools (no XCTest needed).
        .executableTarget(name: "CoreCheck", dependencies: ["MusePoolCore"]),
    ]
)
