// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "ble-scan",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "ble-scan",
            path: "Sources",
            linkerSettings: [
                .linkedFramework("CoreBluetooth"),
            ]
        ),
    ]
)
