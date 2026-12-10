// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "JLPTCore",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "JLPTDomain", targets: ["JLPTDomain"]),
        .library(name: "JLPTData", targets: ["JLPTData"])
    ],
    targets: [
        .target(name: "JLPTDomain"),
        .target(name: "JLPTData", dependencies: ["JLPTDomain"]),
        .testTarget(name: "JLPTDomainTests", dependencies: ["JLPTDomain"]),
        .testTarget(name: "JLPTDataTests", dependencies: ["JLPTData", "JLPTDomain"], resources: [.copy("Fixtures")])
    ]
)
