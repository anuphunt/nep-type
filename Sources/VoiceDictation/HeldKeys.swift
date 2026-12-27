import AppKit

/// A key-down as the dictation sees it.
public struct VoiceKey {
    public enum Kind: Equatable { case optionV, escape, tab, enter, delete, text(String), other }
    public let kind: Kind, isRepeat: Bool, event: NSEvent?

    public init(_ kind: Kind, isRepeat: Bool = false, event: NSEvent? = nil) {
        self.kind = kind; self.isRepeat = isRepeat; self.event = event
    }

    public init(_ event: NSEvent) {
        let mods = event.modifierFlags.intersection([.command, .control, .option])
        let shift = event.modifierFlags.contains(.shift)
        let text = event.characters ?? ""
        let types = !text.isEmpty && mods.isDisjoint(with: [.command, .control])
            // Arrows and function keys arrive as private-use characters.
            && text.unicodeScalars.allSatisfy { $0.value >= 0x20 && $0.value != 0x7f && !(0xf700...0xf8ff).contains($0.value) }
        let kind: Kind = switch event.keyCode {
        case 53 where mods.isEmpty: .escape
        case 48 where mods.isEmpty && !shift: .tab
        case 48: .other
        case 36, 76: mods.isEmpty ? .enter : .other
        case 51: mods.isEmpty ? .delete : .other
        default:
            if mods == .option, !shift, event.charactersIgnoringModifiers?.lowercased() == "v" { .optionV }
            else if types { .text(text) }
            else { .other }
        }
        self.init(kind, isRepeat: event.isARepeat, event: event)
    }
}

/// What the person typed during a dictation, entered after the dictated text.
struct HeldKeys {
    enum Item { case text(String, NSEvent?), mode(@MainActor () -> Void) }
    private enum Entry { case item(Item), gap }
    private var entries: [Entry] = []
    /// A key that types nothing was pressed; it is not applied, and the person is told.
    private(set) var skipped = false

    var isEmpty: Bool { entries.isEmpty }
    var hasMode: Bool { entries.contains { if case .item(.mode) = $0 { true } else { false } } }

    mutating func add(_ key: VoiceKey) {
        switch key.kind {
        case .text(let text): entries.append(.item(.text(text, key.event)))
        case .enter, .tab:
            skipped = true
            entries.append(.gap)
        case .delete:
            // As on screen: the last thing typed goes, also when the mode changed after it.
            if let last = entries.lastIndex(where: { if case .item(.mode) = $0 { false } else { true } }) { entries.remove(at: last) }
            else { skipped = true }
        case .optionV, .escape, .other: skipped = true
        }
    }
    /// A mode change keeps its place among the characters.
    mutating func add(mode change: @escaping @MainActor () -> Void) { entries.append(.item(.mode(change))) }

    /// Return and Tab between two characters become one space, so the words are not joined.
    var items: [Item] {
        var result: [Item] = [], previous: String?, gap = false
        for entry in entries {
            switch entry {
            case .gap: gap = true
            case .item(let item):
                if case .text(let text, _) = item {
                    if gap, let previous, previous.last != " ", text.first != " " { result.append(.text(" ", nil)) }
                    previous = text
                    gap = false
                }
                result.append(item)
            }
        }
        return result
    }
}
