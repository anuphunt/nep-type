import XCTest
@testable import NepaliCore

final class EnglishSuggestionsTests: XCTestCase {
    override class func setUp() {
        super.setUp()
        let project = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        setenv("NEPTYPE_ALIAS_INDEX", project.appendingPathComponent("data/compiled/google-ne-aliases.tsv").path, 1)
        setenv("NEPTYPE_AKSHARANTAR_INDEX", project.appendingPathComponent("data/compiled/aksharantar-indiccorp-v1.tsv").path, 1)
    }

    func testEnglishWordDecodesOptionalCorrection() throws {
        let engine = Transliterator()
        let corrected = try XCTUnwrap(engine.englishSuggestions(before: "teh", after: ""))
        XCTAssertEqual(corrected.word, "teh")
        XCTAssertEqual(corrected.suggestions.first, "the")
        XCTAssertEqual(corrected.correction, "the")

        let plain = try XCTUnwrap(engine.englishSuggestions(before: "hel", after: ""))
        XCTAssertEqual(plain.word, "hel")
        XCTAssertTrue(plain.suggestions.contains("hello"))
        XCTAssertNil(plain.correction)

        let wich = try XCTUnwrap(engine.englishSuggestions(before: "wich", after: ""))
        XCTAssertEqual(wich.suggestions, ["which", "with", "rich"])
        XCTAssertNil(wich.correction)

        XCTAssertNil(engine.englishSuggestions(before: "me@exa", after: ""))
    }

    func testExplicitModeAndLegacyDefault() throws {
        let engine = Transliterator()
        let legacy = try XCTUnwrap(engine.englishSuggestions(before: "teh", after: ""))
        let english = try XCTUnwrap(engine.englishSuggestions(before: "teh", after: "", mode: .english))
        XCTAssertEqual(legacy, english)
        XCTAssertEqual(english.correction, "the")

        let mixed = try XCTUnwrap(engine.englishSuggestions(before: "teh", after: "", mode: .nepali))
        XCTAssertEqual(mixed.correction, "the")
        let allNepali = try XCTUnwrap(engine.englishSuggestions(before: "teh", after: "", mode: .allNepali))
        XCTAssertEqual(allNepali.word, "teh")
        XCTAssertNil(allNepali.correction)
    }

    func testNepaliEnglishSaysWhichSuggestionsBelongInItsBar() throws {
        let engine = Transliterator()
        let its = try XCTUnwrap(engine.englishSuggestions(before: "its", after: "", mode: .nepali))
        XCTAssertEqual(its.nepaliEnglish, ["it's"])
        XCTAssertEqual(its.suggestions, ["it's", "itself"])
        XCTAssertNil(its.correction)
        XCTAssertEqual(try XCTUnwrap(engine.englishSuggestions(before: "hello, london", after: "", mode: .nepali, written: "london")).nepaliEnglish, ["London"])
        XCTAssertEqual(try XCTUnwrap(engine.englishSuggestions(before: "hello, london", after: "", mode: .nepali, written: "लन्डन")).nepaliEnglish, [])
        XCTAssertEqual(try XCTUnwrap(engine.englishSuggestions(before: "pani", after: "", mode: .nepali)).nepaliEnglish, [])
        XCTAssertEqual(try XCTUnwrap(engine.englishSuggestions(before: "its", after: "", mode: .english)).nepaliEnglish, [])
    }

    func testClippedBeforeAndLineStateInput() throws {
        let engine = Transliterator()
        let clipped = try XCTUnwrap(engine.englishSuggestions(before: "ordinary existing message teh", after: "", mode: .english, clippedBefore: true))
        XCTAssertEqual(clipped.correction, "the")

        XCTAssertNil(engine.englishSuggestions(before: "`open teh", after: "", mode: .nepali, clippedBefore: true))

        var state = engine.seedLineState(before: "", clippedBefore: false)
        XCTAssertFalse(state.inside)
        XCTAssertTrue(state.startKnown)
        let opened = engine.lineState(state, appending: "`" + String(repeating: "abcdefghij", count: 6))
        XCTAssertTrue(opened.inside)
        // The visible suffix has no backtick, but the tracked state still knows the caret is inside code.
        XCTAssertNil(engine.englishSuggestions(before: String(repeating: "abcdefghij", count: 2) + " teh", after: "", mode: .nepali, clippedBefore: true, lineState: opened))
        let closed = engine.lineState(opened, appending: "`")
        XCTAssertFalse(closed.inside)
        let afterClose = try XCTUnwrap(engine.englishSuggestions(before: String(repeating: "a", count: 60) + "` teh", after: "", mode: .english, clippedBefore: true, lineState: closed))
        XCTAssertEqual(afterClose.correction, "the")
        let removed = engine.lineState(opened, backspace: "`")
        XCTAssertFalse(removed.inside)
        XCTAssertFalse(engine.resetLineState().inside)
        state = engine.seedLineState(before: "line\n`open", clippedBefore: true)
        XCTAssertTrue(state.startKnown && state.inside)
    }
}
