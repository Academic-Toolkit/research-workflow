// swift-tools-version: 6.2
import PackageDescription

// A test-only package: it has no product. Run it from the repository root with
//   swift test --package-path plugins/research-grants/tests
let package = Package(
    name: "GrantDocumentsTests",
    // The tests use Regex, which needs this system or a newer one.
    platforms: [.macOS(.v13)],
    targets: [
        .testTarget(name: "GrantDocumentsTests", path: "Tests/GrantDocumentsTests")
    ]
)
