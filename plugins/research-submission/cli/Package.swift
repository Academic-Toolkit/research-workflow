// swift-tools-version: 6.0
// research-submission: the tools of the research-submission plugin (macOS only, #42).

import PackageDescription

let package = Package(
    name: "ResearchSubmission",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "research-submission", targets: ["ResearchSubmissionCLI"]),
        .library(name: "ResearchSubmissionKit", targets: ["ResearchSubmissionKit"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.5.0"),
        .package(url: "https://github.com/jpsim/Yams.git", from: "5.1.0"),
    ],
    targets: [
        .target(
            name: "ResearchSubmissionKit",
            dependencies: [.product(name: "Yams", package: "Yams")]
        ),
        .executableTarget(
            name: "ResearchSubmissionCLI",
            dependencies: [
                "ResearchSubmissionKit",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .testTarget(
            name: "ResearchSubmissionKitTests",
            dependencies: ["ResearchSubmissionKit"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
