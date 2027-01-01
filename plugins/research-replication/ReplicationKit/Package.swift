// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ReplicationKit",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "ReplicationKit", targets: ["ReplicationKit"]),
        .executable(name: "replication", targets: ["replication"])
    ],
    targets: [
        .target(name: "ReplicationKit"),
        .executableTarget(name: "replication", dependencies: ["ReplicationKit"]),
        .testTarget(name: "ReplicationKitTests", dependencies: ["ReplicationKit"])
    ]
)
