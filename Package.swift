// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "OysterCat",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "OysterCat", targets: ["OysterCat"])
    ],
    targets: [
        .executableTarget(
            name: "OysterCat",
            path: "Sources/OysterCat",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreText"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("Carbon")
            ]
        )
    ]
)
