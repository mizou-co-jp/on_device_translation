// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "on_device_translation",
    platforms: [
        .iOS("26.0")
    ],
    products: [
        .library(name: "on-device-translation", targets: ["on_device_translation"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework")
    ],
    targets: [
        .target(
            name: "on_device_translation",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework")
            ],
            resources: [
                // The plugin collects no data and uses no required-reason APIs;
                // the manifest declares that explicitly.
                .process("PrivacyInfo.xcprivacy"),
            ]
        )
    ]
)
