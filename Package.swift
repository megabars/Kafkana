// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Kafkana",
    platforms: [
        .macOS(.v14),
    ],
    dependencies: [
        .package(url: "https://github.com/swift-server/swift-kafka-client", exact: "1.0.0-alpha.1"),
        .package(url: "https://github.com/apple/swift-log", from: "1.5.0"),
    ],
    targets: [
        .executableTarget(
            name: "Kafkana",
            dependencies: [
                .product(name: "Kafka", package: "swift-kafka-client"),
                .product(name: "Logging", package: "swift-log"),
            ],
            path: "Sources/Kafkana",
            resources: [
                .process("Resources"),
            ]
        ),
    ]
)
