import XCTest
@testable import NepaliCore

final class LearnedChoicesTests: XCTestCase {
    private var suite = ""
    private var defaults: UserDefaults!
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    override func setUp() {
        suite = "neptype.test.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }
    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        InputSession.learned = [:]
    }
    private func store() -> LearnedChoices {
        LearnedChoices(defaults: defaults, key: "learned", savedKey: "saved", pendingKey: "pending", now: start)
    }

    func testANewPersonStoresNothing() {
        let learned = store()
        XCTAssertTrue(learned.preferences.isEmpty)
        learned.use("pani", value: "पनि", language: .nepali, now: start)
        XCTAssertNil(defaults.object(forKey: "learned"))
    }

    func testEarlierSavedAndWaitingSpellingsAreImportedOnce() {
        defaults.set(["pani": "पानी", "office": "office"], forKey: "saved")
        defaults.set(["ghar": "घार"], forKey: "pending")
        let learned = store()
        XCTAssertEqual(learned.preferences, ["pani": "पानी", "office": "office"])
        XCTAssertNil(defaults.object(forKey: "saved"))
        XCTAssertNil(defaults.object(forKey: "pending"))
        XCTAssertNotNil(defaults.string(forKey: "learned"))
        // A waiting word needs one more pick, and the table survives a restart.
        learned.pick("ghar", value: "घार", language: .nepali, now: start)
        XCTAssertEqual(store().preferences, ["pani": "पानी", "office": "office", "ghar": "घार"])
    }

    func testAWordWithACapitalInsideHasItsOwnKey() {
        for (roman, key) in [("pani,", "pani"), ("Pani", "pani"), ("PANI", "pani"), ("guNa", "guNa"), ("(GuNa)", "guNa"), ("saMsAr", "saMsAr")] {
            XCTAssertEqual(LearnedChoices.spelling(roman), key)
        }
        let learned = store()
        for _ in 0..<2 { learned.pick("guNa", value: "गुना", language: .nepali, keyboard: true, now: start) }
        XCTAssertEqual(learned.preferences, ["guNa": "गुना"])
        var composer = Composer()
        composer.setPreferredSpellings(learned.preferences)
        composer.setSource("guNa guna")
        XCTAssertEqual(composer.suggestions(at: 1)?.choices.first, "गुना")
        var fresh = Composer()
        fresh.setSource("guNa guna")
        XCTAssertNotEqual(fresh.suggestions(at: 1)?.choices.first, "गुना")
        XCTAssertEqual(composer.suggestions(at: 6)?.choices, fresh.suggestions(at: 6)?.choices)
        // Tapping the Roman word counts against it, so it can be undone.
        for _ in 0..<4 { learned.pick("guNa", value: "guNa", language: .nepali, keyboard: true, now: start) }
        XCTAssertNotEqual(learned.preferences["guNa"], "गुना")
    }

    func testTwoPicksPutAWordFirstInASession() {
        let learned = store()
        var session = InputSession()
        _ = session.append("pani")
        let other = session.candidates.first { $0 != session.candidates[0] && $0 != "pani" }!
        learned.pick("pani", value: other, language: .nepali, now: start)
        XCTAssertTrue(learned.preferences.isEmpty)
        learned.pick("pani", value: other, language: .nepali, now: start)
        XCTAssertEqual(learned.preferences, ["pani": other])
        InputSession.learned = learned.preferences
        session.refreshLearned()
        XCTAssertEqual(session.candidates.first, other)
        XCTAssertEqual(session.markedText, other)
        XCTAssertTrue(session.candidates.contains("pani"))
        // A copy made before the pick follows the words learned now, not a map of its own.
        var copy = InputSession()
        _ = copy.append("pani")
        XCTAssertEqual(copy.candidates.first, other)
        InputSession.learned = [:]
        copy.refreshLearned()
        XCTAssertNotEqual(copy.candidates.first, other)
    }

    func testAKeyboardCountsTheRomanWordOnlyAgainstALearnedWord() {
        let learned = store()
        learned.pick("ghar", value: "ghar", language: .nepali, keyboard: true, now: start)
        XCTAssertNil(defaults.object(forKey: "learned"))
        for _ in 0..<2 { learned.pick("bus", value: "बस", language: .nepali, keyboard: true, now: start) }
        XCTAssertEqual(learned.preferences, ["bus": "बस"])
        for _ in 0..<2 { learned.pick("bus", value: "bus", language: .nepali, keyboard: true, now: start) }
        // The Roman word leads again: it is what the engine writes first for `bus` anyway.
        XCTAssertEqual(learned.preferences, ["bus": "bus"])
    }

    func testEnglishTypingAndProtectedFieldsLearnNothing() {
        let learned = store()
        for _ in 0..<2 { learned.pick("pani", value: "पानी", language: .english, now: start) }
        XCTAssertNil(defaults.object(forKey: "learned"))
        XCTAssertTrue(LearnedChoices.mayLearn(literal: false, secure: false))
        XCTAssertFalse(LearnedChoices.mayLearn(literal: true, secure: false))
        XCTAssertFalse(LearnedChoices.mayLearn(literal: false, secure: true))
    }

    func testAUseReachesTheEngineOnlyForALearnedWord() {
        defaults.set(["pani": "पानी"], forKey: "saved")
        let learned = store()
        let imported = defaults.string(forKey: "learned")
        learned.use("ghar", value: "घर", language: .nepali, now: start.addingTimeInterval(3 * 86_400))
        learned.use("pani", value: "पनि", language: .nepali, now: start.addingTimeInterval(3 * 86_400))
        XCTAssertEqual(defaults.string(forKey: "learned"), imported)
        // Marks typed around the word are not part of its spelling.
        learned.use("(pani,", value: "(पानी,", language: .nepali, now: start.addingTimeInterval(3 * 86_400))
        XCTAssertNotEqual(defaults.string(forKey: "learned"), imported)
    }

    func testATableFromANewerVersionIsLeftAsItIs() {
        let newer = #"{"v":2,"spellings":{"pani":{"t":1,"words":{"पानी":300}}}}"#
        defaults.set(newer, forKey: "learned")
        defaults.set(["ghar": "घर"], forKey: "saved")
        let learned = store()
        XCTAssertFalse(learned.usable)
        XCTAssertTrue(learned.preferences.isEmpty)
        learned.pick("pani", value: "पानी", language: .nepali, now: start)
        learned.pick("pani", value: "पानी", language: .nepali, now: start)
        XCTAssertEqual(defaults.string(forKey: "learned"), newer)
        XCTAssertEqual(defaults.dictionary(forKey: "saved") as? [String: String], ["ghar": "घर"])
    }

    func testResetForgetsEverything() {
        defaults.set(["pani": "पानी"], forKey: "saved")
        let learned = store()
        learned.reset()
        XCTAssertTrue(learned.preferences.isEmpty)
        XCTAssertNil(defaults.object(forKey: "learned"))
        XCTAssertTrue(store().preferences.isEmpty)
    }
}
