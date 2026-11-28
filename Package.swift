// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "macRecorder",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "macRecorder", targets: ["macRecorder"])
    ],
    targets: [
        .executableTarget(
            name: "macRecorder",
            path: "Sources/macRecorder"
        ),
        .testTarget(
            name: "macRecorderTests",
            dependencies: ["macRecorder"],
            path: "Tests/macRecorderTests"
        )
    ]
)
