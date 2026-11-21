// swift-tools-version: 5.9
import PackageDescription
import AppleProductTypes

let package = Package(
    name: "Inventory",
    platforms: [.iOS("17.0")],
    products: [
        .iOSApplication(name: "Inventory", targets: ["AppModule"],
            bundleIdentifier: "works.corres.inventorypilot", teamIdentifier: "",
            displayVersion: "0.1", bundleVersion: "1",
            appIcon: .placeholder(icon: .cart), accentColor: .presetColor(.teal),
            supportedDeviceFamilies: [.phone, .pad],
            supportedInterfaceOrientations: [.portrait])
    ],
    targets: [.executableTarget(name: "AppModule", path: "Sources")]
)
