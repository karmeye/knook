@testable import AppShell
import XCTest

final class AppLaunchConfigurationTests: XCTestCase {
    func testPrefersKnookEnvironmentOverrides() {
        let configuration = AppLaunchConfiguration(environment: [
            "KNOOK_FORCE_ONBOARDING": "1",
            "KNOOK_WORK": "15",
            "KNOOK_BREAK": "7",
        ])

        XCTAssertTrue(configuration.forceOnboarding)
        XCTAssertEqual(configuration.workIntervalOverride, 15)
        XCTAssertEqual(configuration.breakDurationOverride, 7)
    }

}
