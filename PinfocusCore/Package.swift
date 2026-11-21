// swift-tools-version: 6.0
import PackageDescription

/// Code shared by Pinfocus for Mac and Pinfocus for iPhone and iPad: the timer's value types, the time
/// formatter, and the Sync layer (#102): the snapshot that travels through iCloud, the device registry, the
/// CloudKit transport, the engine that drives it, and the phone's focus shield (its policy and its Screen Time calls).
let package = Package(
    name: "PinfocusCore",
    platforms: [.macOS(.v13), .iOS("16.1")],
    products: [
        .library(name: "PinfocusCore", targets: ["PinfocusCore"]),
    ],
    targets: [
        .target(name: "PinfocusCore"),
        .testTarget(name: "PinfocusCoreTests", dependencies: ["PinfocusCore"]),
    ]
)
