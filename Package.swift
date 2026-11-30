// swift-tools-version:5.9
// Nucleus — a modern, native, hackable text editor for macOS.
// Copyright (C) 2026 The Nucleus Contributors. Licensed under GPL-3.0-or-later.

import PackageDescription

let package = Package(
    name: "Nucleus",
    platforms: [
        .macOS(.v14),
        .iOS(.v17) // NucleusCore is platform-neutral so an iPad app can reuse it later.
    ],
    products: [
        .executable(name: "Nucleus", targets: ["NucleusApp"]),
        .library(name: "NucleusCore", targets: ["NucleusCore"])
    ],
    targets: [
        // Pure Swift + Foundation: settings, themes, grammars, highlighting, git, commands.
        .target(name: "NucleusCore"),
        // The macOS app: SwiftUI shell + AppKit text editing + JavaScriptCore packages.
        .executableTarget(
            name: "NucleusApp",
            dependencies: ["NucleusCore"]
        ),
        .testTarget(
            name: "NucleusCoreTests",
            dependencies: ["NucleusCore"]
        )
    ]
)
