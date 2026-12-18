// swift-tools-version: 6.0

import PackageDescription

// OpenScreens for Linux: the Remote Desktop client of the Mac, iPhone and
// iPad apps, in a GTK 4 window.
//
//   swift build -c release --package-path Apps/Linux
//   Apps/Linux/.build/release/openscreens
//
// It needs GTK 4's development files (libgtk-4-dev on Debian and Ubuntu,
// gtk4 on Arch and Fedora).
let package = Package(
    name: "OpenScreensLinux",
    products: [
        .executable(name: "openscreens", targets: ["OpenScreens"]),
    ],
    dependencies: [
        .package(path: "../../Packages/RDP"),
    ],
    targets: [
        .systemLibrary(
            name: "CGtk",
            pkgConfig: "gtk4",
            providers: [.apt(["libgtk-4-dev"])]
        ),
        .executableTarget(
            name: "OpenScreens",
            dependencies: [
                "CGtk",
                .product(name: "RDP", package: "RDP"),
                .product(name: "RDPTools", package: "RDP"),
            ],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
    ]
)
