// swift-tools-version: 6.2
import PackageDescription

// A test-only package: it has no product. Run it from the repository root with
//   swift test --package-path plugins/research-replication/tests
let package = Package(
    name: "ResearchReplicationTests",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "../ReplicationKit")],
    targets: [
        .testTarget(
            name: "ResearchReplicationTests",
            dependencies: ["ReplicationKit"],
            path: "Tests/ResearchReplicationTests"
        )
    ]
)
