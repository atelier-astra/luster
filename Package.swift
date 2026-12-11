// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Luster",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Luster", targets: ["Luster"])
    ],
    targets: [
        .executableTarget(
            name: "Luster",
            path: "Sources/Luster",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("CoreServices"),
                .linkedFramework("IOKit"),
                .linkedFramework("SwiftUI")
            ]
        )
    ],
    swiftLanguageModes: [.v6]
)
