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

    func testSpaceBeforePurnabiramIsOffUntilPickedAndShared() throws {
        let name = "local.neptype.purnabiram-test.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let pad = MacPurnabiramSpace(defaults), inputMethod = MacPurnabiramSpace(defaults)
        XCTAssertFalse(pad.isOn)
        defaults.set("damaged", forKey: MacPurnabiramSpace.key)
        XCTAssertFalse(pad.isOn, "an unreadable value is off")
        inputMethod.isOn = true
        XCTAssertTrue(pad.isOn, "one value for both")
    }

    func testSpaceBeforePurnabiramReachesTheEngine() {
        let engine = Transliterator()
        func typed() -> String? { var session = InputSession(); return session.append("ghar.") ? session.candidates.first : nil }
        XCTAssertEqual(engine.fullStop(after: "घर ", language: .nepali), FullStop(mark: "।", replacesSpace: true))
        XCTAssertNil(engine.purnabiram(after: "घर ", language: .nepali))
        XCTAssertEqual(typed(), "घर।")
        InputSession.purnabiramSpace = true
        defer { InputSession.purnabiramSpace = false }
        let spaced = FullStop(mark: "\u{a0}।", replacesSpace: true)
        XCTAssertEqual(engine.fullStop(after: "घर ", language: .nepali), spaced)
        XCTAssertEqual(engine.purnabiram(after: "घर ", language: .nepali), spaced)
        XCTAssertNil(engine.purnabiram(after: "", language: .nepali))
        XCTAssertEqual(engine.fullStopChoices(after: "घर\u{a0}।", language: .nepali), ["\u{a0}।", "."])
        XCTAssertEqual(typed(), "घर\u{a0}।")
        var composer = Composer()
        composer.setSource("ghar.")
        XCTAssertEqual(composer.output, "घर।", "a pad has its own setting")
        composer.setPurnabiramSpace(true)
        XCTAssertEqual(composer.output, "घर\u{a0}।")
    }
}
