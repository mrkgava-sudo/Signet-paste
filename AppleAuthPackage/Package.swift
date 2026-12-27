// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AppleAuth",
    platforms: [.iOS(.v13), .macOS(.v12)],
    products: [.library(name: "AppleAuth", targets: ["AppleAuth"])],
    targets: [
        .binaryTarget(
            name: "apple_auth",
            url: "https://github.com/apple-auth/apple-auth/releases/download/v0.1.6/apple_auth.xcframework.zip",
            checksum: "009f2dfe676080209be48386c1a1ad0029770ab31a1689d2175db8640aa0b73f"
        ),
        .target(
            name: "AppleAuth",
            dependencies: ["apple_auth"],
            path: "Sources/AppleAuth",
            linkerSettings: [
                .linkedLibrary("c++"),
                .linkedLibrary("z"),
                .linkedFramework("CoreFoundation")
            ]
        )
    ]
)
