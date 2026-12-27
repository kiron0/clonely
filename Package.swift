// swift-tools-version: 5.10
import Foundation
import PackageDescription

let core = "Sources/Clonely/Core"
let appCoreFiles = [
    "Models/CloneEdit.swift", "Models/ClonelyConfig.swift",
    "Services/NotificationService.swift", "Services/RunningMonitor.swift", "Services/ShortcutManager.swift",
]
let appHelpers = ["AppIconStore.swift", "ClonelyComponents.swift"]
let sharedHelpers = ["ClonelyAppearance", "ClonelyDialog", "ClonelyGlyph", "ClonelyTextField", "ClonelyTheme"]
    .map { "UI/Helpers/\($0).swift" }

func kitFiles(in folder: String) -> [String] {
    let path = "\(Context.packageDirectory)/\(core)/\(folder)"
    let names = (try? FileManager.default.contentsOfDirectory(atPath: path)) ?? []
    return names.map { "\(folder)/\($0)" }.filter { $0.hasSuffix(".swift") && !appCoreFiles.contains($0) }.sorted()
}

let package = Package(
    name: "Clonely",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "ClonelyKit", path: core, exclude: ["Config", "Launcher"] + appCoreFiles),
        .target(name: "ClonelyUI", path: "Sources/Clonely/UI/Helpers", exclude: appHelpers),
        .executableTarget(
            name: "clonely-launcher",
            dependencies: ["ClonelyKit", "ClonelyUI"],
            path: "\(core)/Launcher"),
        .executableTarget(
            name: "Clonely",
            dependencies: ["ClonelyKit", "ClonelyUI"],
            path: "Sources/Clonely",
            exclude: ["Core/Helpers", "Core/Launcher"] + sharedHelpers
                + (kitFiles(in: "Models") + kitFiles(in: "Services")).map { "Core/\($0)" },
            sources: ["App", "UI", "Core/Config"] + appCoreFiles.map { "Core/\($0)" }),
        .testTarget(name: "ClonelyTests", dependencies: ["ClonelyKit"], path: "Tests/ClonelyTests"),
    ]
)
