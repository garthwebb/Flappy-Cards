// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "FlappyCardsCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "FlappyCardsCore", targets: ["FlappyCardsCore"]),
    ],
    targets: [
        .target(name: "FlappyCardsCore"),
        .executableTarget(name: "FlappySim", dependencies: ["FlappyCardsCore"]),
        .testTarget(name: "FlappyCardsCoreTests", dependencies: ["FlappyCardsCore"]),
    ]
)
