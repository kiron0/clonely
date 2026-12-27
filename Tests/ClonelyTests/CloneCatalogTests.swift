import XCTest
@testable import ClonelyKit

final class CloneCatalogTests: BundleTestCase {
    private func sampleProfile(_ profileKey: String, app: String, applicationID: String) -> Clone {
        let path = output.appending(path: profileKey + ".app")
        let data = CloneData.browserFolder(profileKey: profileKey, userHome: tmp.path)
        return .init(installedBundle: path, name: profileKey, profileKey: profileKey, sourceID: applicationID,
                     sourcePath: "/Applications/\(app).app", linkSchemes: [], browserData: data,
                     copiedRelease: nil, bootstrapRevision: nil)
    }

    func testFilters() {
        let slack = sampleProfile("slack-2", app: "Slack", applicationID: "com.x.slack")
        XCTAssertTrue(SidebarFilter.all.includes(slack, running: []))
        XCTAssertFalse(SidebarFilter.running.includes(slack, running: ["other"]))
        XCTAssertTrue(SidebarFilter.running.includes(slack, running: ["slack-2"]))
        XCTAssertTrue(SidebarFilter.app("com.x.slack").includes(slack, running: []))
        XCTAssertFalse(SidebarFilter.app("com.x.claude").includes(slack, running: []))
    }

    func testSourceAppsAreGroupedCountedAndSorted() {
        let apps = SourceApp.groupedSources(from: [
            sampleProfile("s1", app: "Slack", applicationID: "com.x.slack"),
            sampleProfile("c1", app: "Claude", applicationID: "com.x.claude"),
            sampleProfile("s2", app: "Slack", applicationID: "com.x.slack"),
        ])
        XCTAssertEqual(apps.map(\.name), ["Claude", "Slack"])
        XCTAssertEqual(apps.map(\.cloneCount), [1, 2])
    }

    func testSortingBySizeMovesTheAppsAndTheirClones() {
        let clones = [
            sampleProfile("chat", app: "ChatGPT", applicationID: "com.x.chat"),
            sampleProfile("home", app: "Claude", applicationID: "com.x.claude"),
            sampleProfile("work", app: "Claude", applicationID: "com.x.claude"),
            sampleProfile("new", app: "Slack", applicationID: "com.x.slack"),
        ]
        func arranged(_ order: CloneOrder, _ sizes: [String: Int64]) -> [[String]] {
            order.arrange(clones, sizes: sizes).map { [$0.app.name] + $0.clones.map(\.name) }
        }
        let sizes: [String: Int64] = ["chat": 800, "home": 500, "work": 700]
        XCTAssertEqual(arranged(.name, sizes), [["ChatGPT", "chat"], ["Claude", "home", "work"], ["Slack", "new"]])
        XCTAssertEqual(arranged(.size, sizes), [["Claude", "work", "home"], ["ChatGPT", "chat"], ["Slack", "new"]])
        XCTAssertEqual(arranged(.size, [:]), arranged(.name, [:]))
    }

    func testSuggestedNameSkipsTakenNumbers() {
        XCTAssertEqual(CloneNaming.suggestion(sourceTitle: "Claude", existing: []), "Claude 2")
        XCTAssertEqual(CloneNaming.suggestion(sourceTitle: "Claude", existing: ["claude 2", "Claude 3"]), "Claude 4")
        XCTAssertEqual(CloneNaming.suggestion(sourceTitle: "Claude", existing: ["Claude 3"]), "Claude 2")
    }

    func testSupportedAppsLeaveOutNativeAppsAndClones() throws {
        let source = try example("Fake")
        _ = try TestBundles.createSampleBundle(
            named: "Native", applicationID: "com.x.native", electron: false, schemes: [], in: tmp)
        let spec = CloneSpec(name: "Fake 2", profileKey: "fake-2", originalApp: try SourceInspection.readSource(source))
        try builder.installCopy(spec, artwork: .sourceArtwork, in: tmp)

        let found = InstalledApps.supported(in: [tmp, tmp.appendingPathComponent("missing")])
        XCTAssertEqual(found.map(\.lastPathComponent), ["Fake.app"])
    }

    func testManyClonesOfOneAppCanExistTogether() throws {
        let source = try example("Fake")
        let target = try SourceInspection.readSource(source)
        let output = tmp.appendingPathComponent("out")
        var slugs: Set<String> = []
        for _ in 0..<6 {
            let name = CloneNaming.suggestion(
                sourceTitle: "Fake", existing: CloneStore.discoverProfiles(installFolder: output, userHome: tmp.path).map(\.name))
            let profileKey = ProfileKey.allocate(for: name, reserving: slugs)
            slugs.insert(profileKey)
            _ = try CloneBuilder(launcherTool: URL(fileURLWithPath: "/bin/ls"))
                .installCopy(CloneSpec(name: name, profileKey: profileKey, originalApp: target), artwork: .sourceArtwork, in: output)
        }
        let clones = CloneStore.discoverProfiles(installFolder: output, userHome: tmp.path)
        XCTAssertEqual(clones.map(\.name), (2...7).map { "Fake \($0)" })
        XCTAssertEqual(Set(clones.map(\.applicationID)).count, 6)
        XCTAssertEqual(Set(clones.map(\.browserData)).count, 6)
    }
}
