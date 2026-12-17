import Foundation

/// Whether the idle bar offers the last copied text for one-tap pasting (#208).
///
/// It never holds or reads the text. iOS asks the user before a keyboard reads the
/// clipboard, so only the clipboard's change count and whether it holds text are
/// checked here, which iOS allows silently. The text is read when the chip is tapped.
struct PasteOffer: Equatable {
    /// A copy is offered for this long after the keyboard first notices it.
    static let lifetime: TimeInterval = 5 * 60

    /// The clipboard's change count when it was last looked at.
    private(set) var count: Int
    /// When that count was first seen (seconds since 1970, kept across keyboard launches).
    private(set) var seenAt: TimeInterval
    /// The count that was pasted, dismissed or already there the first time the keyboard ran.
    private(set) var used: Int

    init(count: Int, seenAt: TimeInterval, used: Int) {
        self.count = count
        self.seenAt = seenAt
        self.used = used
    }

    /// Notes the clipboard. A count not seen before starts a new five minutes.
    mutating func observe(count: Int, now: TimeInterval) {
        guard count != self.count else { return }
        self.count = count
        seenAt = now
    }

    /// Whether the chip may show: text copied since the last paste or dismissal, within five minutes.
    func offers(hasText: Bool, now: TimeInterval) -> Bool {
        hasText && count != used && now >= seenAt && now - seenAt <= Self.lifetime
    }

    /// Seconds until the offer runs out, or nil when nothing is offered.
    func remaining(now: TimeInterval) -> TimeInterval? {
        guard count != used, now >= seenAt else { return nil }
        let left = Self.lifetime - (now - seenAt)
        return left > 0 ? left : nil
    }

    /// The current copy was pasted or set aside: it is not offered again.
    mutating func use() { used = count }
}

extension PasteOffer {
    private static let countKey = "pasteOffer.count"
    private static let seenKey = "pasteOffer.seenAt"
    private static let usedKey = "pasteOffer.used"

    /// The saved offer. The first time, whatever is already on the clipboard counts as used,
    /// so installing the keyboard never offers an old copy.
    static func load(_ defaults: UserDefaults, currentCount: Int, now: TimeInterval) -> PasteOffer {
        guard defaults.object(forKey: usedKey) != nil else {
            return PasteOffer(count: currentCount, seenAt: now, used: currentCount)
        }
        return PasteOffer(count: defaults.integer(forKey: countKey),
                          seenAt: defaults.double(forKey: seenKey),
                          used: defaults.integer(forKey: usedKey))
    }

    /// Saves only counts and a time: never any clipboard text.
    func save(_ defaults: UserDefaults) {
        defaults.set(count, forKey: Self.countKey)
        defaults.set(seenAt, forKey: Self.seenKey)
        defaults.set(used, forKey: Self.usedKey)
    }
}
