// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Koklo",
    platforms: [.macOS(.v26)],
    targets: [
        // Data and rules of the browser. No windows and nothing Apple-only, so it can move to Windows later.
        .target(name: "KokloCore"),
        .executableTarget(name: "Koklo", dependencies: ["KokloCore"]),
        .testTarget(name: "KokloCoreTests", dependencies: ["KokloCore"], resources: [.copy("Fixtures")]),
    ]
)
