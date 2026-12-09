import Foundation
import Core
import XCTest

final class SettingsStoreTests: XCTestCase {
    func testDefaultFileURLUsesLowercaseDirectory() {
        XCTAssertEqual(SettingsStore.defaultFileURL.lastPathComponent, "settings.json")
        XCTAssertEqual(SettingsStore.defaultFileURL.deletingLastPathComponent().lastPathComponent, "knook")
    }

    func testSettingsStorePersistsAndLoadsSettings() throws {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let fileURL = directory.appendingPathComponent("settings.json")
        let store = SettingsStore(fileURL: fileURL)

        var settings = AppSettings.default
        try store.save(settings)

        let loaded = try store.load()

        XCTAssertEqual(loaded.schemaVersion, AppSettings.currentSchemaVersion)
        XCTAssertEqual(loaded.breakSettings, settings.breakSettings)
        XCTAssertEqual(loaded.smartPauseSettings, settings.smartPauseSettings)
    }
}
