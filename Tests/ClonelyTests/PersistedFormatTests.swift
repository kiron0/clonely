import XCTest
@testable import ClonelyKit

final class PersistedFormatTests: XCTestCase {
    func testVersionOneManifestRetainsItsOriginalKeys() throws {
        let fixture = Data("""
        {
          "format": 1, "name": "Studio", "appName": "Lantern", "appBundleID": "test.lantern",
          "appVersion": "4.1 (51)", "icon": "badge:blue:S", "date": 12345
        }
        """.utf8)
        let manifest = try JSONDecoder().decode(BackupManifest.self, from: fixture)
        XCTAssertEqual(manifest.sourceTitle, "Lantern")
        XCTAssertEqual(manifest.releaseNumber, "4.1 (51)")
        XCTAssertEqual(CloneIcon(recipeString: manifest.icon), .marked(.systemBlue, letter: "S"))
        let saved = try JSONEncoder().encode(manifest)
        let expected = try XCTUnwrap(JSONSerialization.jsonObject(with: fixture) as? NSDictionary)
        XCTAssertEqual(try JSONSerialization.jsonObject(with: saved) as? NSDictionary, expected)
    }

    func testExistingBundlesStillIdentifyTheSourceAndProfile() throws {
        let fields = [
            "ClonelyTargetBundleID": "test.lantern", "ClonelyTargetPath": "/Applications/Lantern.app",
            "ClonelyTargetExecutable": "light", "ClonelyCloneSlug": "studio", "ClonelyCloneName": "Studio",
            "ClonelySourceVersion": "4.1 (51)", "ClonelyLauncherVersion": "8"
        ]
        let saved = try XCTUnwrap(LaunchManifest(metadata: fields))
        XCTAssertEqual(saved, LaunchManifest(sourceID: "test.lantern", sourcePath: "/Applications/Lantern.app",
                                             sourceBinary: "light", profileKey: "studio", name: "Studio",
                                             copiedRelease: "4.1 (51)", bootstrapRevision: "8"))
    }

    func testSavedArtworkUsesStableColorNames() {
        let recipes: [(String, CloneIcon)] = [
            ("original", .sourceArtwork), ("custom", .importedImage),
            ("badge:red:R", .marked(.systemRed, letter: "R")),
            ("badge:orange:O", .marked(.systemOrange, letter: "O")),
            ("badge:yellow:Y", .marked(.systemYellow, letter: "Y")),
            ("badge:green:G", .marked(.systemGreen, letter: "G")),
            ("badge:blue:B", .marked(.systemBlue, letter: "B")),
            ("badge:purple:P", .marked(.systemPurple, letter: "P")),
            ("badge:pink:K", .marked(.systemPink, letter: "K"))
        ]
        for (stored, artwork) in recipes {
            XCTAssertEqual(CloneIcon(recipeString: stored), artwork)
            XCTAssertEqual(artwork.recipeString, stored)
        }
    }
}
