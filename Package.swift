// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "StreamMuxer",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "StreamMuxer", targets: ["StreamMuxer"])
    ],
    targets: [
        .executableTarget(
            name: "StreamMuxer",
            path: "Sources/StreamMuxer",
            resources: [
                .process("Resources")
            ]
        )
    ]
)
