// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "AuthenticLogin",
    platforms: [.iOS(.v16)],
    products: [
        .library(name: "AuthenticLogin", targets: ["AuthenticLogin"]),
    ],
    targets: [
        .target(name: "AuthenticLogin"),
        .testTarget(name: "AuthenticLoginTests", dependencies: ["AuthenticLogin"]),
    ]
)
