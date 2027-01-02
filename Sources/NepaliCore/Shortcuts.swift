import Foundation

/// Shortcuts: texts and dates the person saves to type with one tap, kept in one file on the
/// device. The shared engine owns the format, the limits and the dates: this class only stores the
/// text it returns. Nothing here is sent anywhere.
public final class Shortcuts {
    public enum Content: Equatable, Sendable {
        case text(String)
        /// The engine's name of a date format, such as `bs-words`.
        case date(String)
    }
    public struct Item: Equatable, Sendable {
        public let label: String
        public let content: Content
        public init(label: String, content: Content) { self.label = label; self.content = content }
        fileprivate var request: [String:Any] {
            switch content {
            case .text(let text): return ["label": label, "text": text]
            case .date(let format): return ["label": label, "date": format]
            }
        }
    }
    /// A saved shortcut and what it types on the day it was asked for.
    public struct Entry: Equatable, Sendable {
        public let item: Item
        /// Nil for a Nepali date after the last year this version has a calendar for.
        public let now: String?
    }
    public struct DateFormat: Equatable, Sendable {
        public let name: String
        public let nepali: Bool
        public let now: String?
    }
    public enum Change {
        case add(Item), replace(Int, Item), remove(Int), move(from: Int, to: Int)
    }
    /// Why the list was not changed.
    public enum Problem: Equatable, Sendable {
        case label, text, line, long, full, notSaved
        /// The list was saved by a newer NepType, so it is left as it is.
        case newer
    }

    private let file: SharedFile
    /// In the order of their buttons.
    public private(set) var entries: [Entry] = []
    /// Why the list cannot be used, as of the last `load`.
    public private(set) var problem: Problem?

    /// `folder` is made when the first shortcut is saved. Without one nothing can be saved.
    public init(folder: URL?) { file = SharedFile(folder: folder, name: "shortcuts.json") }

    /// Reads the list again, with its dates for the local day of `now`.
    public func load(now: Date = Date()) {
        if let text = file.read() { use(ask(text, now: now)) } else { forget(.notSaved) }
    }

    /// The stored list is read again first. Nil when the change is saved.
    public func change(_ change: Change, now: Date = Date()) -> Problem? {
        guard let text = file.read() else { forget(.notSaved); return .notSaved }
        let request: [String:Any]
        switch change {
        case .add(let item): request = ["add": item.request]
        case .replace(let at, let item): request = ["replace": ["at": at, "item": item.request] as [String:Any]]
        case .remove(let at): request = ["remove": at]
        case .move(let from, let to): request = ["move": ["from": from, "to": to]]
        }
        guard let reply = ask(text, request, now: now) else { forget(.newer); return .newer }
        if let error = reply["error"] as? String {
            use(reply)
            switch error {
            case "label": return .label
            case "text": return .text
            case "line": return .line
            case "long": return .long
            case "full": return .full
            default: return .notSaved
            }
        }
        guard file.write(reply["table"] as! String) else { return .notSaved }
        use(reply)
        return nil
    }

    /// Every date format, in the order the form shows them.
    public static func dateFormats(now: Date = Date()) -> [DateFormat] {
        let formats = RustEngine.query(["op": "shortcutDates", "today": today(now)]) as? [[String:Any]] ?? []
        return formats.map { DateFormat(name: $0["date"] as! String, nepali: $0["calendar"] as? String == "nepali", now: $0["text"] as? String) }
    }

    /// The phone's local day in the English calendar, whatever calendar the phone is set to.
    private static func today(_ now: Date) -> [String:Int] {
        let day = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: now)
        return ["year": day.year!, "month": day.month!, "day": day.day!]
    }
    private func ask(_ table: String, _ request: [String:Any] = [:], now: Date) -> [String:Any]? {
        RustEngine.query(request.merging(["op": "shortcuts", "table": table, "today": Self.today(now)]) { first, _ in first }) as? [String:Any]
    }
    private func use(_ reply: [String:Any]?) {
        guard let reply else { forget(.newer); return }
        problem = nil
        entries = (reply["items"] as! [[String:Any]]).map {
            let content = ($0["text"] as? String).map(Content.text) ?? .date($0["date"] as! String)
            return Entry(item: Item(label: $0["label"] as! String, content: content), now: $0["now"] as? String)
        }
    }
    private func forget(_ problem: Problem) {
        self.problem = problem
        entries = []
    }
}
