// swift-tools-version: 5.9
// LucidOS overlay app — Swift Package scaffold.
//
// A Swift Package is used for the scaffold because it is plain text,
// reviewable, and buildable from the command line on a Mac
// (`swift build` / `open Package.swift` in Xcode). For distribution the
// package can later be embedded in a real .xcodeproj app target — see
// macos_app/README.md for the conversion steps. AppKit/SwiftUI imports
// compile only on macOS; this package cannot be built in Linux CI.

import PackageDescription

let package = Package(
    name: "LucidOS",
    platforms: [
        .macOS(.v14)
    ],
    targets: [
        .executableTarget(
            name: "LucidOSApp",
            path: "Sources/LucidOSApp"
        ),
        .testTarget(
            name: "LucidOSAppTests",
            dependencies: ["LucidOSApp"],
            path: "Tests/LucidOSAppTests"
        ),
    ]
)
