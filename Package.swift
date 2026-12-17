// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Luster",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Luster", targets: ["Luster"]),
        .library(name: "LusterCore", targets: ["LusterCore"])
    ],
    targets: [
        .target(
            name: "LusterCore",
            path: "Sources/LusterCore",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("CoreServices"),
                .linkedFramework("IOKit"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("UserNotifications")
            ]
        ),
        .executableTarget(
            name: "Luster",
            dependencies: ["LusterCore"],
            path: "Sources/Luster",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Quartz"),
                .linkedFramework("SwiftUI")
            ]
        ),
        .testTarget(
            name: "LusterTests",
            dependencies: ["LusterCore"],
            path: "Tests/LusterTests"
        )
    ],
    swiftLanguageModes: [.v6]
)
