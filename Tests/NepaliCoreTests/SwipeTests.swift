import XCTest
@testable import NepaliCore

final class SwipeTests: XCTestCase {
    private let keys: [SwipeKey] = {
        let rows = [("qwertyuiop", 18.0, 8.0), ("asdfghjkl", 36.0, 62.0), ("zxcvbnm", 54.0, 116.0)]
        var keys: [SwipeKey] = []
        for (letters, x0, y) in rows {
            for (index, letter) in letters.enumerated() {
                let centerX = x0 + Double(index) * 36.0
                keys.append(SwipeKey(letter: String(letter), x: centerX - 16, y: y, width: 32, height: 43))
            }
        }
        return keys
    }()

    private func path(_ word: String) -> [[Double]] {
        var centers: [Character: (Double, Double)] = [:]
        for key in keys { centers[Character(key.letter)] = (key.x + key.width / 2, key.y + key.height / 2) }
        var points: [[Double]] = []
        var previous: Character?
        for letter in word {
            let (x, y) = centers[letter]!
            if previous == letter {
                let r = 7.0
                points += [[x + r, y], [x + r, y - r], [x - r, y - r], [x - r, y + r], [x + r, y + r], [x, y]]
            } else {
                points.append([x, y])
            }
            previous = letter
        }
        return points
    }

    func testWarmAndDecodeCommonWords() throws {
        let engine = Transliterator()
        XCTAssertTrue(engine.swipeWarm(keys: keys))
        XCTAssertEqual(engine.swipe(points: path("hello"), keys: keys, letterCase: "lower").first, "hello")
        XCTAssertEqual(engine.swipe(points: path("world"), keys: keys, letterCase: "lower").first, "world")
        XCTAssertEqual(engine.swipe(points: path("world"), keys: keys, letterCase: "title").first, "World")
        XCTAssertEqual(engine.swipe(points: path("world"), keys: keys, letterCase: "upper").first, "WORLD")
        XCTAssertEqual(engine.swipe(points: path("iphone"), keys: keys, letterCase: "lower").first, "iPhone")
    }

    private func session(_ language: TypingLanguage) -> InputSession {
        var session = InputSession()
        session.setLanguage(language)
        return session
    }

    func testNepaliChoicesCarryTheirSpelling() {
        XCTAssertTrue(Transliterator().swipeWarm(keys: keys, mode: .allNepali))
        var session = session(.allNepali)
        let choices = session.swipe(points: path("janchu"), keys: keys, letterCase: "lower")
        XCTAssertEqual(choices.first, SwipeChoice(text: "जान्छु", roman: "janchu"))
        XCTAssertEqual(choices.last, SwipeChoice(text: "janchu", roman: "janchu"))
        XCTAssertTrue(session.swiped(choices[0]))
        XCTAssertEqual(session.context, ["janchu"])
    }

    func testSwipeWritesAWordFromMyWords() {
        MyWords.current = ["pani": "पानि"]
        defer { MyWords.current = [:] }
        XCTAssertEqual(session(.allNepali).swipe(points: path("pani"), keys: keys, letterCase: "lower").first, SwipeChoice(text: "पानि", roman: "pani"))
    }

    func testNepaliSwipesWithoutAnAnswerGiveNoChoices() {
        let session = session(.nepali)
        XCTAssertTrue(session.swipe(points: [], keys: keys, letterCase: "lower").isEmpty)
        XCTAssertTrue(session.swipe(points: path("janchu"), keys: [], letterCase: "lower").isEmpty)
        XCTAssertTrue(session.swipe(points: [[.infinity, 0]], keys: keys, letterCase: "lower").isEmpty)
        XCTAssertTrue(InputSession.swipeChoices(nil).isEmpty)
        XCTAssertTrue(InputSession.swipeChoices(["choices": "bad"]).isEmpty)
        XCTAssertTrue(InputSession.swipeChoices(["choices": [["text": "घर"]]]).isEmpty)
    }

    func testInvalidGeometryAndShortPathsFailSafely() {
        let engine = Transliterator()
        XCTAssertFalse(engine.swipeWarm(keys: []))
        XCTAssertFalse(engine.swipeWarm(keys: [SwipeKey(letter: "a", x: 0, y: 0, width: 0, height: 10)]))
        XCTAssertTrue(engine.swipe(points: [], keys: keys, letterCase: "lower").isEmpty)
        XCTAssertTrue(engine.swipe(points: [[10, 10], [11, 11]], keys: keys, letterCase: "lower").isEmpty)
        XCTAssertTrue(engine.swipe(points: path("hello"), keys: [], letterCase: "lower").isEmpty)
        // Adapter/FFI failure paths return empty/false instead of trapping.
        XCTAssertTrue(engine.swipe(points: [[Double.infinity, 0]], keys: keys, letterCase: "lower").isEmpty)
        XCTAssertFalse(engine.swipeWarm(keys: [SwipeKey(letter: "a", x: .nan, y: 0, width: 32, height: 43)]))
    }
}
