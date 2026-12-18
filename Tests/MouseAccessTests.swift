import ApplicationServices
import XCTest
@testable import FlowModInput

final class MouseAccessTests: XCTestCase {
    func testSettingsPaneBoundaries() {
        for (major, minor, expected) in [
            (14, 0, "Accessibility"),
            (26, 6, "Accessibility"),
            (27, 0, "Device Control and Data Access"),
            (27, 2, "Device Control and Data Access"),
            (27, 3, "System & App Protection Override"),
            (28, 0, "System & App Protection Override")
        ] {
            let version = OperatingSystemVersion(majorVersion: major, minorVersion: minor, patchVersion: 1)
            XCTAssertEqual(MouseAccess.paneName(for: version), expected)
        }
    }

    func testSilentCheckAndExplicitRequestHaveSameScope() {
        let check = MouseAccess.options(prompt: false)
        let request = MouseAccess.options(prompt: true)
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        XCTAssertNil(check[prompt])
        XCTAssertEqual(request[prompt] as? Bool, true)
        if #available(macOS 27.3, *) {
            let target = kAXTrustedCheckOptionTargetBundleIdentifier as String
            for options in [check, request] {
                XCTAssertEqual(options[target] as? String, kAXTrustedCheckTargetAllApplications as String)
            }
        } else {
            XCTAssertTrue(check.isEmpty)
            XCTAssertEqual(request.count, 1)
        }
    }

    func testRevocationAndRestoration() {
        XCTAssertEqual(MouseAccess.action(granted: false, running: true, disabled: false, shouldStart: false), .stop)
        XCTAssertEqual(MouseAccess.action(granted: false, running: false, disabled: false, shouldStart: true), .none)
        XCTAssertEqual(MouseAccess.action(granted: true, running: false, disabled: false, shouldStart: true), .start)
        XCTAssertEqual(MouseAccess.action(granted: true, running: true, disabled: false, shouldStart: true), .none)
    }

    func testDisableAndFailedStartupDoNotAutomaticallyRestart() {
        XCTAssertEqual(MouseAccess.action(granted: true, running: false, disabled: true, shouldStart: true), .none)
        XCTAssertEqual(MouseAccess.action(granted: true, running: false, disabled: false, shouldStart: false), .none)
    }
}
