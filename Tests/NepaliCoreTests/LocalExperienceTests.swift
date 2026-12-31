import XCTest
@testable import NepaliCore

final class LocalExperienceTests: XCTestCase {
    func testDraftRoundTripDeletionAndPrivatePreferences() throws {
        let suite = "neptype.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: directory) }
        let store = LocalExperience(defaults: defaults, directory: directory)
        var composer = Composer()
        composer.setSource("pani office janchu")
        let offered = composer.engine.candidates(for: "pani")
        store.remember("pani", value: offered.first!, candidates: offered)
        XCTAssertTrue(store.spellings.isEmpty)
        let alternative = offered.first { $0 != offered.first && $0 != "pani" }!
        store.remember("pani", value: alternative, candidates: offered)
        XCTAssertTrue(store.spellings.isEmpty, "one pick is not enough")
        store.remember("pani", value: alternative, candidates: offered)
        store.remember("email@example.com", value: "private", candidates: ["private"])
        store.remember("ghar", value: "not offered", candidates: offered)
        XCTAssertEqual(store.spellings, ["pani": alternative])
        composer.setPreferredSpellings(store.spellings)
        XCTAssertEqual(composer.suggestions(at: 1)?.choices.first, alternative)
        XCTAssertTrue(store.saveDraft(composer.state))
        var restored = Composer()
        XCTAssertTrue(LocalExperience(defaults: defaults, directory: directory).restore(into: &restored))
        // Loading preferences must not rewrite an already-entered draft.
        // On relaunch, preferences apply to the newly restored source.
        XCTAssertTrue(composer.output.hasPrefix("पनि"))
        XCTAssertTrue(restored.output.hasPrefix(alternative))
        XCTAssertEqual(restored.state.source, composer.state.source)
        // One stray pick of the engine's word lowers the learned word without erasing it.
        store.remember("pani", value: offered.first!, candidates: offered)
        XCTAssertEqual(store.spellings, ["pani": alternative])
        store.remember("pani", value: offered.first!, candidates: offered)
        XCTAssertNotEqual(store.spellings["pani"], alternative)
        store.resetSpellings()
        XCTAssertTrue(LocalExperience(defaults: defaults, directory: directory).spellings.isEmpty)
        XCTAssertTrue(store.clearDraft())
        XCTAssertNil(store.loadDraft())
    }
    func testADraftKeepsAChoiceTheEngineNoLongerOffers() throws {
        // A word update can take a spelling away after it was chosen.
        let suite = "neptype.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: directory) }
        let store = LocalExperience(defaults: defaults, directory: directory)
        var composer = Composer()
        composer.setSource("haina ghar")
        let removed = "हैनँ"
        XCTAssertFalse(composer.engine.candidates(for: "haina").contains(removed))
        var saved = composer.state
        saved.overrides = [0: removed]
        XCTAssertTrue(store.saveDraft(saved))
        var restored = Composer()
        XCTAssertTrue(LocalExperience(defaults: defaults, directory: directory).restore(into: &restored))
        XCTAssertEqual(restored.output, "\(removed) घर")
        XCTAssertEqual(restored.state.source, "haina ghar")
    }
    func testSpellingsSavedByAnEarlierVersionKeepTheirPlace() {
        let suite = "neptype.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(["pani": "पानी"], forKey: "neptype.experience.v1.spellings")
        let store = LocalExperience(defaults: defaults, persistent: false)
        XCTAssertEqual(store.spellings, ["pani": "पानी"])
        XCTAssertNil(defaults.object(forKey: "neptype.experience.v1.spellings"))
        XCTAssertEqual(LocalExperience(defaults: defaults, persistent: false).spellings, ["pani": "पानी"])
    }
    func testPreferencesNeverRewriteLiteralOrExplicitChoices() {
        var composer = Composer()
        composer.setPreferredSpellings(["pani":"पानी", "office":"not an offered candidate"])
        composer.setSource("pani https://pani.com `pani` office")
        let originalOutput = composer.output
        XCTAssertEqual(composer.suggestions(at: 1)?.choices.first, "पानी")
        XCTAssertTrue(composer.output.contains("https://pani.com `pani` office"))
        let token = composer.engine.tokens(in: composer.state.source).first!
        composer.choose("pani", for: token)
        XCTAssertTrue(composer.output.hasPrefix("pani"))
        composer.undo()
        XCTAssertEqual(composer.output, originalOutput)
        composer.setLanguage(.english)
        XCTAssertEqual(composer.output, composer.state.source)
    }
}
