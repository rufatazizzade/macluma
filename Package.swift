// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacLuma",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "MacLuma", targets: ["MacLuma"])
    ],
    targets: [
        .target(
            name: "MacLumaCore",
            path: "Sources/MacLumaCore",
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
            name: "MacLuma",
            dependencies: ["MacLumaCore"],
            path: "Sources/MacLuma",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("AVFoundation")
            ]
        ),
        .testTarget(
            name: "MacLumaTests",
            dependencies: ["MacLumaCore"],
            path: "Tests/MacLumaTests"
        )
    ]
)
