// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TSAdder",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "TSAdder", targets: ["TSAdder"])
    ],
    dependencies: [],
    targets: [
        .executableTarget(
            name: "TSAdder",
            dependencies: [],
            path: "Sources/TSAdder",
            resources: []
        ),
        .testTarget(
            name: "TSAdderTests",
            dependencies: ["TSAdder"],
            path: "Tests/TSAdderTests"
        )
    ]
)
