// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Clext",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Clext",
            path: "Sources/Clext",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .testTarget(name: "ClextTests", dependencies: ["Clext"])
    ],
    swiftLanguageModes: [.v5]
)
