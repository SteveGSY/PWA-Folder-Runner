// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PWAFolderRunner",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "PWAFolderRunner", targets: ["PWAFolderRunner"])
    ],
    targets: [
        .executableTarget(name: "PWAFolderRunner", path: "Sources/PWAFolderRunner")
    ]
)
