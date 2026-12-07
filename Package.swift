// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Timetracker",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Timetracker", targets: ["Timetracker"]),
    ],
    targets: [
        // Pure logic: model, persistence, timer state machine, aggregation, label formatting.
        .target(name: "TimetrackerCore"),
        // The SwiftUI menu bar app.
        .executableTarget(name: "Timetracker", dependencies: ["TimetrackerCore"]),
        .testTarget(name: "TimetrackerCoreTests", dependencies: ["TimetrackerCore"]),
    ]
)
