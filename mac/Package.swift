// swift-tools-version:5.10
import PackageDescription

// AyseKern: Daten, Abgleich und Rechnungslogik ohne Oberfläche. AyseCRM: die Mac-App (SwiftUI).
let package = Package(
  name: "AyseCRM",
  platforms: [.macOS(.v14)],
  targets: [
    .target(name: "AyseKern"),
    .executableTarget(name: "AyseCRM", dependencies: ["AyseKern"]),
    .testTarget(name: "AyseTests", dependencies: ["AyseKern", "AyseCRM"], resources: [.copy("paritaet.json"), .copy("betrieb.json")]),
  ]
)
