// swift-tools-version: 6.0
import PackageDescription

// A test-only package: it has no product. Run it from the repository root with
//   swift test --package-path plugins/research-grants/tests
let package = Package(
    name: "GrantDocumentsTests",
    targets: [
        .testTarget(name: "GrantDocumentsTests", path: "Tests/GrantDocumentsTests")
    ]
)
