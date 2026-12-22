import XCTest
@testable import NepaliCore

final class PendingLettersTests: XCTestCase {
    private func typed(_ text: String) -> InputSession { var session = InputSession(); _ = session.append(text); return session }
    private func run(_ seconds: TimeInterval) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
    /// Waits as long as a busy test machine needs, then a moment more to catch a second call.
    private func wait(until done: () -> Bool) {
        let limit = Date().addingTimeInterval(30)
        while !done(), Date() < limit { run(0.01) }
        run(0.1)
    }

    func testFastLettersEndAsTheSameWord() {
        let pending = PendingLetters(); pending.delay = 0.05
        var shown = 0; pending.ready = { shown += 1 }
        for letter in "namaste" { pending.add(String(letter), to: InputSession()) }
        XCTAssertEqual(pending.letters, "namaste")
        wait { shown > 0 }
        XCTAssertEqual(shown, 1)
        XCTAssertEqual(pending.finish(InputSession()).candidates, typed("namaste").candidates)
        XCTAssertTrue(pending.isEmpty)
    }

    func testFinishTakesEveryLetterAtOnce() {
        let pending = PendingLetters(); pending.delay = 0.05
        for letter in "ghar" { pending.add(String(letter), to: InputSession()) }
        XCTAssertEqual(pending.finish(InputSession()).roman, "ghar")
        pending.add("m", to: InputSession())
        XCTAssertEqual(pending.finish(InputSession()).roman, "m", "waits for the lookup already running")
    }

    func testOldAnswerIsNotUsedForTheSameLettersLater() {
        let pending = PendingLetters(); pending.delay = 0.05
        var shown = 0; pending.ready = { shown += 1 }
        pending.add("n", to: InputSession()); pending.add("a", to: InputSession())
        let first = pending.finish(InputSession())
        pending.add("n", to: first)
        wait { shown > 0 }
        XCTAssertEqual(shown, 1)
        XCTAssertEqual(pending.finish(first).roman, "nan")
    }

    func testDeletedAndClearedLettersAreGone() {
        let pending = PendingLetters(); pending.delay = 0.05
        var shown = 0; pending.ready = { shown += 1 }
        pending.add("m", to: InputSession()); pending.add("a", to: InputSession()); pending.removeLast()
        XCTAssertEqual(pending.finish(InputSession()).roman, "m")
        pending.add("x", to: InputSession()); pending.removeLast()
        pending.add("y", to: InputSession()); pending.clear()
        run(0.3)
        XCTAssertEqual(shown, 0)
        XCTAssertTrue(pending.isEmpty)
    }
}
