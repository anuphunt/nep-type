import XCTest
@testable import NepaliCore

final class MacNepaliDigitsTests: XCTestCase {
    func testPadAndInputMethodShareOneValueAndKeepAnOldChoice() throws {
        let sharedName = "local.neptype.digits-test.\(UUID().uuidString)"
        let oldName = sharedName + ".old"
        let shared = try XCTUnwrap(UserDefaults(suiteName: sharedName))
        let old = try XCTUnwrap(UserDefaults(suiteName: oldName))
        defer { shared.removePersistentDomain(forName: sharedName); old.removePersistentDomain(forName: oldName) }
        old.set(false, forKey: "neptypePadNepaliDigits")
        let pad = MacNepaliDigits(shared, legacy: (old, "neptypePadNepaliDigits"))
        let inputMethod = MacNepaliDigits(shared)
        XCTAssertEqual(pad.saved, false, "a choice saved before sharing is kept")
        XCTAssertNil(inputMethod.saved)
        pad.saved = true
        XCTAssertEqual(inputMethod.saved, true, "one value for both")
        XCTAssertNil(old.object(forKey: "neptypePadNepaliDigits"), "the old copy is moved, not kept twice")
        inputMethod.saved = false
        XCTAssertEqual(pad.saved, false)
        inputMethod.saved = nil
        XCTAssertNil(pad.saved)
    }
}
