import XCTest
@testable import NepaliCore

final class MacNepaliDigitsTests: XCTestCase {
    func testPadAndInputMethodShareEachModesChoiceAndKeepAnOldOne() throws {
        let sharedName = "local.neptype.digits-test.\(UUID().uuidString)"
        let oldName = sharedName + ".old"
        let shared = try XCTUnwrap(UserDefaults(suiteName: sharedName))
        let old = try XCTUnwrap(UserDefaults(suiteName: oldName))
        defer { shared.removePersistentDomain(forName: sharedName); old.removePersistentDomain(forName: oldName) }
        old.set(false, forKey: "neptypePadNepaliDigits")
        let pad = MacNepaliDigits(shared, legacy: (old, "neptypePadNepaliDigits"))
        let inputMethod = MacNepaliDigits(shared)
        XCTAssertEqual(pad.saved, [.allNepali: false], "a choice saved before sharing is kept, for All Nepali only")
        XCTAssertEqual(inputMethod.saved, [:])
        pad[.nepali] = true
        XCTAssertEqual(inputMethod.saved, [.nepali: true], "one value for both")
        XCTAssertEqual(pad.saved, [.nepali: true, .allNepali: false], "the other mode and its old copy stay")
        pad[.allNepali] = true
        XCTAssertEqual(shared.object(forKey: "NepaliDigits") as? Bool, true, "the key of earlier versions")
        XCTAssertNil(old.object(forKey: "neptypePadNepaliDigits"), "the old copy is moved, not kept twice")
        inputMethod[.allNepali] = false
        XCTAssertEqual(pad.saved, [.nepali: true, .allNepali: false])
        inputMethod[.allNepali] = nil
        XCTAssertNil(pad[.allNepali])
        inputMethod[.english] = true
        XCTAssertEqual(pad.saved, [.nepali: true], "English has no choice")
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
