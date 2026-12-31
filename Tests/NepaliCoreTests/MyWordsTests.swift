import XCTest
@testable import NepaliCore

final class MyWordsTests: XCTestCase {
    private var folder: URL!
    private var file: URL { folder.appendingPathComponent("my-words.json") }
    override func setUp() { folder = FileManager.default.temporaryDirectory.appendingPathComponent("neptype.test.\(UUID().uuidString)") }
    override func tearDown() {
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        try? FileManager.default.removeItem(at: folder)
        MyWords.current = [:]
        InputSession.learned = [:]
    }
    private func text() throws -> String { try String(contentsOf: file, encoding: .utf8) }
    private func put(_ text: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try text.write(to: file, atomically: true, encoding: .utf8)
    }
    private func excluded(_ url: URL) throws -> Bool? {
        try URL(fileURLWithPath: url.path).resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup
    }

    func testAWordIsKeptAndTypedWith() throws {
        let words = MyWords(folder: folder)
        words.load()
        XCTAssertNil(words.problem)
        XCTAssertTrue(words.entries.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path), "nothing is written before a word is saved")
        XCTAssertNil(words.change(saving: .init(roman: "Neptype", word: " नेप्टाइप ")))
        XCTAssertNil(words.change(saving: .init(roman: "iphone", word: "iPhone")))
        XCTAssertEqual(try text(), #"{"v":1,"words":{"iphone":"iPhone","neptype":"नेप्टाइप"}}"#)
        MyWords.current = [:]
        let again = MyWords(folder: folder)
        XCTAssertTrue(again.load())
        XCTAssertFalse(again.load())
        XCTAssertEqual(again.entries, [.init(roman: "iphone", word: "iPhone"), .init(roman: "neptype", word: "नेप्टाइप")])
        for language in [TypingLanguage.nepali, .allNepali] {
            var session = InputSession()
            session.setLanguage(language)
            _ = session.append("neptypema")
            XCTAssertEqual(session.candidates.first, "नेप्टाइपमा")
        }
        XCTAssertEqual(Transliterator().englishSuggestions(before: "iphone", after: "")?.suggestions.first, "iPhone")
    }

    func testSavingShowsInTheWordBeingTyped() {
        let words = MyWords(folder: folder)
        var session = InputSession()
        _ = session.append("ram")
        XCTAssertNil(words.change(saving: .init(roman: "ram", word: "रामु")))
        session.refreshLearned()
        XCTAssertEqual(session.candidates.first, "रामु")
        XCTAssertNil(words.change(removing: "ram"))
        session.refreshLearned()
        XCTAssertEqual(session.candidates.first, "राम")
    }

    func testEveryChangeReadsTheFileAgain() {
        let app = MyWords(folder: folder), keyboard = MyWords(folder: folder)
        app.load(); keyboard.load()
        XCTAssertNil(keyboard.change(saving: .init(roman: "ram", word: "रामु")))
        XCTAssertNil(app.change(saving: .init(roman: "sita", word: "सिता")))
        XCTAssertEqual(app.entries.map(\.roman), ["ram", "sita"])
    }

    func testProblems() throws {
        let words = MyWords(folder: folder)
        XCTAssertEqual(words.change(saving: .init(roman: "ram1", word: "राम")), .spelling)
        XCTAssertEqual(words.change(saving: .init(roman: "ram", word: "रा\nम")), .notSaved)
        XCTAssertEqual(words.change(saving: .init(roman: String(repeating: "a", count: 65), word: "राम")), .long)
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
        XCTAssertNil(words.change(saving: .init(roman: "sujal", word: "सुजल")))
        XCTAssertEqual(words.change(saving: .init(roman: "Sujal", word: "सुजाल")), .exists("सुजल"))
        XCTAssertEqual(words.entries, [.init(roman: "sujal", word: "सुजल")])
        XCTAssertNil(words.change(saving: .init(roman: "Sujal", word: "सुजाल"), replacing: true))
        XCTAssertNil(words.change(removing: "sujal", saving: .init(roman: "sujall", word: "सुजाल")))
        XCTAssertEqual(words.entries, [.init(roman: "sujall", word: "सुजाल")])
        XCTAssertEqual(MyWords(folder: nil).change(saving: .init(roman: "ram", word: "राम")), .notSaved)
    }

    func testAFullList() throws {
        let letters = "abcdefghijklmnopqrstuvwxyz".map(String.init)
        let names = letters.flatMap { a in letters.map { "saved" + a + $0 } }.prefix(500)
        try put("{\"v\":1,\"words\":{" + names.map { "\"\($0)\":\"शब्द\"" }.joined(separator: ",") + "}}")
        let words = MyWords(folder: folder)
        let before = try text()
        XCTAssertEqual(words.change(saving: .init(roman: "ram", word: "राम")), .full)
        XCTAssertEqual(words.entries.count, 500)
        XCTAssertEqual(try text(), before)
    }

    func testAListFromANewerVersionIsLeftAlone() throws {
        let newer = #"{"v":2,"words":{"ram":"रामु"}}"#
        try put(newer)
        let words = MyWords(folder: folder)
        words.load()
        XCTAssertEqual(words.problem, .newer)
        XCTAssertEqual(words.change(saving: .init(roman: "sita", word: "सिता")), .newer)
        XCTAssertTrue(MyWords.current.isEmpty)
        XCTAssertEqual(try text(), newer)
    }

    func testAnUnreadableFileIsNotOverwritten() throws {
        let words = MyWords(folder: folder)
        XCTAssertNil(words.change(saving: .init(roman: "ram", word: "रामु")))
        let before = try text()
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)
        XCTAssertEqual(words.change(saving: .init(roman: "sita", word: "सिता")), .notSaved)
        words.load()
        XCTAssertEqual(words.problem, .notSaved)
        XCTAssertTrue(MyWords.current.isEmpty)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        XCTAssertEqual(try text(), before)
        words.load()
        XCTAssertEqual(MyWords.current, ["ram": "रामु"])
    }

    func testAFailedWriteChangesNothing() throws {
        let words = MyWords(folder: folder)
        XCTAssertNil(words.change(saving: .init(roman: "ram", word: "रामु")))
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
        XCTAssertEqual(words.change(saving: .init(roman: "sita", word: "सिता")), .notSaved)
        XCTAssertEqual(MyWords.current, ["ram": "रामु"])
        XCTAssertFalse(words.wait(for: "sita"))
    }

    #if !os(Linux)
    func testNothingIsBackedUp() throws {
        let words = MyWords(folder: folder)
        for roman in ["ram", "sita"] {
            XCTAssertNil(words.change(saving: .init(roman: roman, word: "क")))
            XCTAssertEqual(try excluded(file), true)
            XCTAssertEqual(try excluded(folder), true)
        }
        XCTAssertTrue(words.wait(for: "hari"))
        XCTAssertEqual(try excluded(folder.appendingPathComponent("my-words-waiting.json")), true)
    }
    #endif

    func testASpellingWaitsOnceForTenMinutes() {
        let words = MyWords(folder: folder), now = Date()
        XCTAssertNil(words.takeWaiting())
        words.wait(for: "neptype", now: now)
        XCTAssertEqual(MyWords(folder: folder).takeWaiting(now: now.addingTimeInterval(599)), "neptype")
        XCTAssertNil(words.takeWaiting(now: now))
        for late in [601.0, -5] {
            words.wait(for: "neptype", now: now)
            XCTAssertNil(words.takeWaiting(now: now.addingTimeInterval(late)))
            XCTAssertNil(words.takeWaiting(now: now), "it was removed")
        }
        // The app never opened: reading the list removes it.
        words.wait(for: "neptype", now: now)
        words.load()
        // A second later, as in the app: asking at the very moment it was saved fails now and then on Linux.
        XCTAssertEqual(words.takeWaiting(now: now.addingTimeInterval(1)), "neptype", "still in time")
        words.wait(for: "neptype", now: now.addingTimeInterval(-601))
        words.load()
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("my-words-waiting.json").path))
    }

    func testWhereAWordComesFrom() {
        let words = MyWords(folder: folder)
        XCTAssertNil(words.entry(typed: "neptype", written: "", language: .nepali))
        XCTAssertNil(words.change(saving: .init(roman: "neptype", word: "नेप्टाइप")))
        XCTAssertEqual(words.entry(typed: "neptypema", written: "", language: .nepali)?.roman, "neptype")
        XCTAssertEqual(words.entry(typed: "", written: "नेप्टाइपको", language: .allNepali)?.roman, "neptype")
        XCTAssertNil(words.entry(typed: "ghar", written: "घर", language: .nepali))
    }

    func testThePadKeepsItsWords() throws {
        let store = LocalExperience(defaults: UserDefaults(suiteName: folder.lastPathComponent)!, directory: folder)
        defer { UserDefaults.standard.removePersistentDomain(forName: folder.lastPathComponent) }
        var pad = Composer()
        pad.setMyWords(["esewa": "इसेवा", "neptype": "नेप्टाइप"])
        pad.setSource("neptype eSewa")
        XCTAssertEqual(pad.output, "नेप्टाइप इसेवा")
        let word = try XCTUnwrap(pad.suggestions(at: 9))
        XCTAssertEqual(word.choices.first, "इसेवा")
        pad.choose("eSewa", for: word.word)
        XCTAssertEqual(pad.output, "नेप्टाइप eSewa")
        XCTAssertTrue(store.saveDraft(pad.state))
        var opened = Composer()
        opened.setMyWords(["esewa": "इसेवा"])
        XCTAssertTrue(store.restore(into: &opened))
        XCTAssertTrue(opened.output.hasSuffix(" eSewa"))
        pad.setMyWords([:])
        pad.setSource("neptype eSewa ghar")
        XCTAssertEqual(pad.output, "नेप्टाइप eSewa घर")
    }

    func testLearningStopsWhereASavedWordComesFirst() {
        let defaults = UserDefaults(suiteName: folder.lastPathComponent)!
        defer { defaults.removePersistentDomain(forName: folder.lastPathComponent) }
        let learned = LearnedChoices(defaults: defaults, key: "learned")
        for _ in 0..<2 { learned.pick("sujal", value: "शुजल", language: .nepali, keyboard: true) }
        XCTAssertEqual(learned.preferences, ["sujal": "शुजल"])
        let table = defaults.string(forKey: "learned")
        MyWords.current = ["sujal": "सुजाल"]
        for _ in 0..<10 { learned.pick("sujal", value: "सुजल", language: .nepali, keyboard: true) }
        XCTAssertEqual(defaults.string(forKey: "learned"), table)
    }
}
