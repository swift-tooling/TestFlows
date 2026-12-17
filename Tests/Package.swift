// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "TestFlowsTests",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "t_testflows", targets: ["TestFlowsTests"]),
    ],
    dependencies: [
        .package(path: ".."),
    ],
    targets: [
        .executableTarget(
            name: "TestFlowsTests",
            dependencies: [
                .product(name: "TestFlows", package: "TestFlows"),
            ]
        ),
    ]
)
