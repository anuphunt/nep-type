import XCTest
@testable import NepaliCore

final class ShortcutsTests: XCTestCase {
    private var folder: URL!
    private var file: URL { folder.appendingPathComponent("shortcuts.json") }
    override func setUp() { folder = FileManager.default.temporaryDirectory.appendingPathComponent("neptype.test.\(UUID().uuidString)") }
    override func tearDown() {
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        try? FileManager.default.removeItem(at: folder)
    }
    private func text() throws -> String { try String(contentsOf: file, encoding: .utf8) }
    private func day(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        Calendar(identifier: .gregorian).date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }
    private let ram = Shortcuts.Item(label: "Name", content: .text(" Ram "))
    private let date = Shortcuts.Item(label: "मिति", content: .date("bs-words"))

    func testShortcutsAreKeptInOrder() throws {
        let app = Shortcuts(folder: folder), keyboard = Shortcuts(folder: folder)
        app.load()
        XCTAssertNil(app.problem)
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path), "nothing is written before a shortcut is saved")
        XCTAssertNil(app.change(.add(ram)))
        XCTAssertNil(app.change(.add(date)))
        XCTAssertEqual(try text(), #"{"v":1,"items":[{"label":"Name","text":" Ram "},{"label":"मिति","date":"bs-words"}]}"#)
        keyboard.load(now: day(2026, 12, 26))
        XCTAssertEqual(keyboard.entries.map(\.item), [ram, date])
        XCTAssertEqual(keyboard.entries.map(\.now), [" Ram ", "२०८३ पुस ११"])
        XCTAssertNil(app.change(.move(from: 1, to: 0)))
        XCTAssertNil(app.change(.replace(1, .init(label: "Name", content: .text("Sita")))))
        XCTAssertNil(app.change(.remove(0)))
        XCTAssertEqual(app.entries.map(\.now), ["Sita"])
    }

    /// The last minute of a day and the first of the next, on the phone's own clock.
    func testTheDateIsTheLocalDay() {
        let list = Shortcuts(folder: folder)
        XCTAssertNil(list.change(.add(date)))
        list.load(now: day(2026, 4, 14, hour: 0).addingTimeInterval(-60))
        XCTAssertEqual(list.entries.first?.now, "२०८२ चैत ३०")
        list.load(now: day(2026, 4, 14, hour: 0))
        XCTAssertEqual(list.entries.first?.now, "२०८३ वैशाख १")
        list.load(now: day(2027, 4, 14))
        XCTAssertEqual(list.entries.first?.item, date)
        XCTAssertNil(list.entries.first?.now)
    }

    func testFormats() {
        let formats = Shortcuts.dateFormats(now: day(2026, 12, 26))
        XCTAssertEqual(formats.map(\.nepali), [true, true, true, true, false, false, false])
        XCTAssertEqual(formats.first, .init(name: "bs-words", nepali: true, now: "२०८३ पुस ११"))
        XCTAssertEqual(formats.last?.now, "२६ डिसेम्बर २०२६")
    }

    func testProblems() throws {
        let list = Shortcuts(folder: folder)
        func problem(_ label: String, _ text: String) -> Shortcuts.Problem? { list.change(.add(.init(label: label, content: .text(text)))) }
        XCTAssertEqual(problem(" ", "a"), .label)
        XCTAssertEqual(problem("a", " "), .text)
        XCTAssertEqual(problem("a", "b\nc"), .line)
        XCTAssertEqual(problem("a", String(repeating: "b", count: 501)), .long)
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
        for _ in 0..<20 { XCTAssertNil(problem("a", "b")) }
        XCTAssertEqual(problem("a", "b"), .full)
        XCTAssertEqual(list.change(.remove(20)), .notSaved)
        XCTAssertEqual(list.entries.count, 20)
        XCTAssertEqual(Shortcuts(folder: nil).change(.add(ram)), .notSaved)
    }

    func testAListFromANewerVersionIsLeftAlone() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try #"{"v":2,"items":[]}"#.write(to: file, atomically: true, encoding: .utf8)
        let list = Shortcuts(folder: folder)
        list.load()
        XCTAssertEqual(list.problem, .newer)
        XCTAssertEqual(list.change(.add(ram)), .newer)
        XCTAssertEqual(try text(), #"{"v":2,"items":[]}"#)
    }

    func testAnUnreadableFileIsNotOverwritten() throws {
        let list = Shortcuts(folder: folder)
        XCTAssertNil(list.change(.add(ram)))
        let before = try text()
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)
        XCTAssertEqual(list.change(.add(date)), .notSaved)
        list.load()
        XCTAssertEqual(list.problem, .notSaved)
        XCTAssertTrue(list.entries.isEmpty)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        XCTAssertEqual(try text(), before)
    }

    #if os(macOS)
    func testShortcutsAreNotInBackups() throws {
        let list = Shortcuts(folder: folder)
        XCTAssertNil(list.change(.add(ram)))
        XCTAssertNil(list.change(.add(date)))
        for url in [folder!, file] {
            XCTAssertEqual(try URL(fileURLWithPath: url.path).resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
        }
    }
    #endif
}
