import XCTest
@testable import NepaliCore

/// The same cases as platforms/windows/tests/input_mode_test.cpp, so both keyboards keep one set of rules.
final class ModeSwitchTests: XCTestCase {
    func testOptionZTurnsEnglishOnAndBackToTheSavedMode() {
        XCTAssertEqual(ModeSwitch.toggleEnglish(.nepali, saved: .nepali), .english)
        XCTAssertEqual(ModeSwitch.toggleEnglish(.allNepali, saved: .allNepali), .english)
        XCTAssertEqual(ModeSwitch.toggleEnglish(.english, saved: .nepali), .nepali)
        XCTAssertEqual(ModeSwitch.toggleEnglish(.english, saved: .allNepali), .allNepali)
        XCTAssertEqual(ModeSwitch.toggleEnglish(.english, saved: .english), .nepali, "English is never a saved mode")
    }

    func testOptionShiftZSwapsTheNepaliModesAndLeavesEnglish() {
        XCTAssertEqual(ModeSwitch.swapNepali(.nepali, saved: .nepali), .allNepali)
        XCTAssertEqual(ModeSwitch.swapNepali(.allNepali, saved: .allNepali), .nepali)
        XCTAssertEqual(ModeSwitch.swapNepali(.english, saved: .nepali), .allNepali)
        XCTAssertEqual(ModeSwitch.swapNepali(.english, saved: .allNepali), .nepali)
    }

    func testNamesMenuLineAndNotice() {
        XCTAssertEqual(ModeSwitch.name(.nepali), "Nepali + EN")
        XCTAssertEqual(ModeSwitch.name(.allNepali), "All Nepali")
        XCTAssertEqual(ModeSwitch.name(.english), "English")
        XCTAssertEqual(ModeSwitch.hint, "Option-Z: English on/off · Option-Shift-Z: Nepali + EN / All Nepali")
        XCTAssertEqual(ModeSwitch.notice(.nepali), "Nepali + EN  ·  Option-Z: English")
        XCTAssertEqual(ModeSwitch.notice(.english), "English  ·  Option-Z: back to Nepali")
    }
}
