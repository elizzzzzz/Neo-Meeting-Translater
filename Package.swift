// swift-tools-version: 6.0
import PackageDescription
import Foundation

let sdk = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent(".local/sdk/sherpa_onnx").path
let package = Package(
    name: "NeoMeetingTranslater",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "NMT", targets: ["NMT"])],
    targets: [
        .target(name: "SpeechKit", cSettings: [.unsafeFlags(["-I", sdk + "/include"])],
                linkerSettings: [.unsafeFlags(["-L", sdk + "/lib", "-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"]), .linkedLibrary("sherpa-onnx-c-api")]),
        .target(name: "NeoCore", dependencies: ["SpeechKit"]),
        .executableTarget(name: "NMT", dependencies: ["NeoCore"]),
        .testTarget(name: "NeoCoreTests", dependencies: ["NeoCore"])
    ]
)
