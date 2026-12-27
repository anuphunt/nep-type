import Foundation

/// What the input method tells the practice screen. Any program can read or forge these words, so
/// they carry no text and no error code, and none of them can open the microphone.
public enum VoicePracticeWord: String, CaseIterable, Sendable {
    case ready, asking, starting, listening, hearing, writing, text, nothing, denied, unavailable, failed, cancelled
    // Causes the person can put right.
    case noMicrophone = "no_mic", microphoneLost = "mic_lost", microphoneBusy = "mic_busy"
    case noSound = "no_sound", lowMemory = "low_memory", secure
}

/// What the practice screen asks of the input method.
public enum VoicePracticeRequest: String, CaseIterable, Sendable { case start, stop, end, check }

/// One message: a known word and the number of the try, and nothing else.
public struct VoicePracticeMessage<Word: RawRepresentable & Equatable & Sendable>: Equatable, Sendable where Word.RawValue == String {
    public let word: Word, number: UInt64
    public init(_ word: Word, number: UInt64) { self.word = word; self.number = number }
    public init?(_ value: String?) {
        let parts = (value ?? "").split(separator: " ", omittingEmptySubsequences: false)
        guard parts.count == 2, let word = Word(rawValue: String(parts[0])), let number = UInt64(parts[1]) else { return nil }
        self.init(word, number: number)
    }
    public var value: String { "\(word.rawValue) \(number)" }
}
public enum VoicePracticeChannel {
    public static let requests = Notification.Name("app.neptype.voice.practice.request")
    public static let states = Notification.Name("app.neptype.voice.practice.state")
}

/// Put in the practice screen's empty box at the click. A start message only asks the input method
/// to look for it; the mark is what shows that the person clicked.
public struct VoicePracticeMark: Equatable, Sendable {
    public let number: UInt64, secret: String
    private static let prefix = "neptype-voice-practice"

    public init() {
        number = UInt64.random(in: 1...UInt64.max)
        secret = (0..<16).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined()
    }
    /// `text` must be one whole mark and nothing more.
    public init?(_ text: String?) {
        let parts = (text ?? "").split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3, parts[0] == Self.prefix, let number = UInt64(parts[1]), number > 0, String(number) == parts[1],
              parts[2].utf8.count == 32, parts[2].utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else { return nil }
        (self.number, secret) = (number, parts[2])
    }
    public var text: String { "\(Self.prefix):\(number):\(secret)" }
}

/// Decides whether a start message is backed by a click in the NepType app.
public struct VoicePracticeGate {
    public struct Program: Equatable, Sendable {
        public var identifier: String?, team: String?
        /// The signature was checked and is intact.
        public var valid: Bool
        public init(identifier: String?, team: String?, valid: Bool) { (self.identifier, self.team, self.valid) = (identifier, team, valid) }
    }
    public enum Answer: Equatable, Sendable { case accepted(UInt64), again(UInt64), refused }

    private let app: String, team: String?
    private var used: [VoicePracticeMark] = []
    /// `app`: the app's identifier, as the build wrote it. `team`: this process's own Team ID, nil
    /// in a local build, which has none; there only the identifier is checked.
    public init(app: String, team: String?) { self.app = app; self.team = team }

    /// `text`: everything in the active client's field. `client`: that client's identifier.
    public mutating func check(text: String?, client: String?, front: Program) -> Answer {
        guard client == app, front.identifier == app, team == nil || (front.valid && front.team == team),
              let mark = VoicePracticeMark(text) else { return .refused }
        if used.contains(mark) { return .again(mark.number) }
        used.append(mark)
        if used.count > 64 { used.removeFirst() }
        return .accepted(mark.number)
    }
}
