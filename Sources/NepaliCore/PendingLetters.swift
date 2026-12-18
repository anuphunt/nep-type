import Foundation

/// Letters already in the text field and not converted yet, so typing never waits for the engine.
/// One lookup runs at a time; letters typed meanwhile then go together, so typing faster than the
/// computer converts skips the steps between. Use it from the main thread only. `word` gives the
/// word as last converted: whatever changes it calls `finish` or `clear` first.
public final class PendingLetters: @unchecked Sendable {
    private final class Lookup: @unchecked Sendable {
        let letters: String
        let done = DispatchGroup()
        var session: InputSession? // written before `done`, read after it
        init(_ letters: String) { self.letters = letters }
    }
    private static let queue = DispatchQueue(label: "app.neptype.conversion", qos: .userInteractive)
    public private(set) var letters = ""
    public var isEmpty: Bool { letters.isEmpty }
    /// Tests make each lookup take this long, as on a slow computer.
    public var delay: TimeInterval = 0
    /// Every letter is converted: the owner calls `finish` and shows the suggestions.
    public var ready: () -> Void = {}
    private var running: Lookup?
    public init() {}

    public func add(_ letter: String, to word: InputSession) { letters += letter; start(word) }

    public func removeLast() {
        letters = String(letters.dropLast())
        if letters.isEmpty { clear() }
    }

    /// An older lookup must never answer for letters typed later, so it is let go.
    public func clear() { letters = ""; running = nil }

    /// `word` with every letter, waiting for its lookup when that is already running.
    public func finish(_ word: InputSession) -> InputSession {
        guard !letters.isEmpty else { return word }
        defer { clear() }
        if let running, running.letters == letters {
            running.done.wait()
            if let session = running.session { return session }
        }
        var session = word
        _ = session.append(letters)
        return session
    }

    private func start(_ word: InputSession) {
        guard running == nil, !letters.isEmpty else { return }
        let lookup = Lookup(letters), delay = delay
        running = lookup
        lookup.done.enter()
        Self.queue.async { [weak self] in
            if delay > 0 { Thread.sleep(forTimeInterval: delay) }
            var session = word
            if session.append(lookup.letters) { lookup.session = session }
            lookup.done.leave()
            DispatchQueue.main.async { self?.ended(lookup, word) }
        }
    }

    /// While letters wait, the word they follow is the one this lookup started from.
    private func ended(_ lookup: Lookup, _ word: InputSession) {
        guard running === lookup else { return }
        if lookup.letters == letters { ready(); return }
        running = nil
        start(word)
    }
}
