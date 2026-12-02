// swift-tools-version: 5.9
// JazzCore — the platform-neutral half of the Otolab iOS app: pitch and chord
// theory, charts, the target-tone engine, accompaniment events, pitch
// detection, spaced review, progression rules, safety gates, the week planner,
// onboarding assessment and the iReal Pro / MusicXML importers. Pure Swift +
// Foundation only, so it builds and tests on Linux as well as in Xcode.
import PackageDescription

let package = Package(
    name: "JazzCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "JazzCore", targets: ["JazzCore"]),
    ],
    targets: [
        .target(name: "JazzCore"),
        .testTarget(name: "JazzCoreTests", dependencies: ["JazzCore"]),
    ]
)
