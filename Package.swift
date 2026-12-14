// swift-tools-version: 5.9
// A Music Ball — Copyright (C) 2026 harmless-bot — GNU GPL-3.0-or-later
import PackageDescription

let package = Package(
    name: "MusicBall",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "MusicBall", targets: ["MusicBall"])],
    targets: [.executableTarget(name: "MusicBall", path: "Sources/MusicBall")]
)
