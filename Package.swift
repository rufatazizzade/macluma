// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacWall",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "MacWall", targets: ["MacWall"])
    ],
    targets: [
        .target(
            name: "MacWallCore",
            path: "Sources/MacWallCore",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("AppKit"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("Metal"),
                .linkedFramework("MetalKit")
            ]
        ),
        .executableTarget(
            name: "MacWall",
            dependencies: ["MacWallCore"],
            path: "Sources/MacWall",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("AVFoundation")
            ]
        ),
        .testTarget(
            name: "MacWallTests",
            dependencies: ["MacWallCore"],
            path: "Tests/MacWallTests"
        )
    ]
)
