// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Aspi",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Aspi", targets: ["BackgroundComputerUse"]),
    ],
    targets: [
        .executableTarget(
            name: "BackgroundComputerUse",
            path: "Sources/BackgroundComputerUse",
            resources: [
                .process("Resources"),
            ]
        ),
        .testTarget(
            name: "BackgroundComputerUseTests",
            dependencies: ["BackgroundComputerUse"],
            path: "Tests/BackgroundComputerUseTests"
        ),
    ]
)
