import XCTest
@testable import NepaliCore

final class VoiceTextTests: XCTestCase {
    private func text(_ raw: String, _ before: String = "", _ after: String = "", _ mode: TypingLanguage = .nepali, flags: UInt32 = 3) -> VoiceText {
        VoiceText.convert(raw, before: before, after: after, mode: mode, flags: flags)
    }

    func testOutputIsSpacedForTheTextAroundIt() {
        guard case .insert(let output, _) = text("म भोलि आउँछु", "आज") else { return XCTFail("no output") }
        XCTAssertTrue(output.hasPrefix(" म भोलि आउँछु"), output)
        XCTAssertEqual(text("घर", "", "।"), .insert(text: "घर", asHeard: nil))
    }

    func testAsHeardIsThereOnlyWhenAWordChanged() {
        XCTAssertEqual(text("म office जान्छु", "घर", "", .allNepali), .insert(text: " म अफिस जान्छु ", asHeard: " म office जान्छु "))
        XCTAssertEqual(text("म office जान्छु"), .insert(text: "म office जान्छु ", asHeard: nil))
    }

    func testNepaliDigitsAreTheFlagsChoice() {
        guard case .insert(let on, _) = text("म 5 बजे आउँछु", mode: .allNepali, flags: 7),
              case .insert(let off, _) = text("म 5 बजे आउँछु", mode: .allNepali, flags: 3) else { return XCTFail("no output") }
        XCTAssertTrue(on.contains("५"), on)
        XCTAssertTrue(off.contains("5"), off)
    }
    private func text(_ raw: String, mode: TypingLanguage, flags: UInt32) -> VoiceText { text(raw, "", "", mode, flags: flags) }

    func testAllFlagsAndNone() {
        XCTAssertEqual(text("म 5 बजे अफिस जान्छु।", mode: .allNepali, flags: 15), .insert(text: "म ५ बजे अफिस जान्छु\u{A0}। ", asHeard: nil))
        XCTAssertEqual(text("म 5 बजे अफिस जान्छु।", mode: .nepali, flags: 0), .insert(text: "म 5 बजे अफिस जान्छु। ", asHeard: nil))
    }

    func testBlankAndTooLongGiveNothing() {
        XCTAssertEqual(text(""), .none)
        XCTAssertEqual(text(" \n"), .none)
        XCTAssertEqual(text(String(repeating: "क", count: 30_000)), .none, "over 65536 bytes: the caller inserts the transcript itself")
    }
}
