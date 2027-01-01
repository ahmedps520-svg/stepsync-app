// swift-tools-version:5.9
// The parts of the game that need no iPhone. The app compiles the same files.
// This package lets them be built and tested on any computer.
import PackageDescription

let package = Package(
    name: "StepCore",
    targets: [
        .target(name: "StepCore", path: "StepSync/Core", resources: [.copy("sync.json")]),
        .executableTarget(name: "stepcli", dependencies: ["StepCore"], path: "Tools/stepcli"),
        .testTarget(name: "CoreTests", dependencies: ["StepCore"], path: "Tests/CoreTests"),
    ]
)
