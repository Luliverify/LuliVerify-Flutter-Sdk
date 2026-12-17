// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "luliverify_flutter",
    platforms: [.iOS("13.0")],
    products: [.library(name: "luliverify-flutter", targets: ["luliverify_flutter"])],
    dependencies: [.package(name: "FlutterFramework", path: "../FlutterFramework")],
    targets: [.target(name: "luliverify_flutter", dependencies: [
        .product(name: "FlutterFramework", package: "FlutterFramework")
    ])]
)
