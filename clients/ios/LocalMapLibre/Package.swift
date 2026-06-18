// swift-tools-version:5.9
import PackageDescription

// Local MapLibre Native build, produced from the `maplibre-native` submodule
// instead of the published maplibre-gl-native-distribution package. Rebuild with:
//
//   clients/ios/bin/build-maplibre-native
//
// project.yml selects between this local package and the published SDK.
let package = Package(
    name: "MapLibre",
    products: [
        .library(name: "MapLibre", targets: ["MapLibre"]),
    ],
    targets: [
        .binaryTarget(name: "MapLibre", path: "MapLibre.xcframework"),
    ]
)
