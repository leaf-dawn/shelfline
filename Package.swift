// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Shelfline",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Shelfline",
            path: "Sources/Shelfline",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Quartz"),
                .linkedFramework("QuickLookThumbnailing"),
                .linkedFramework("UniformTypeIdentifiers"),
                .linkedFramework("UserNotifications")
            ]
        ),
        .testTarget(
            name: "ShelflineTests",
            dependencies: ["Shelfline"],
            path: "Tests/ShelflineTests"
        )
    ]
)
