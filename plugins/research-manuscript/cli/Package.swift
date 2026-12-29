// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "research-manuscript",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "research-manuscript", targets: ["research-manuscript"])],
    dependencies: [.package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0")],
    targets: [
        .target(name: "ManuscriptKit"),
        .executableTarget(name: "research-manuscript", dependencies: [
            "ManuscriptKit", .product(name: "ArgumentParser", package: "swift-argument-parser"),
        ]),
        .testTarget(name: "ManuscriptKitTests", dependencies: ["ManuscriptKit"], exclude: ["Fixtures"]),
    ]
)
