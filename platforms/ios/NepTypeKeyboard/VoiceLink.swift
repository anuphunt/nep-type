import UIKit

extension UIDevice {
    /// iPhones with one have screens that are less tall.
    @MainActor var hasHomeButton: Bool {
        let size = UIScreen.main.bounds.size
        return userInterfaceIdiom == .phone && max(size.width, size.height) / min(size.width, size.height) < 1.9
    }
}

/// What the keyboard and the app say to each other about voice typing. Dictated text crosses only
/// here, in memory: it is never written to a file, to defaults or to a log.
enum VoiceLink {
    /// The App Group's name in front is what lets two programs of one group find the port.
    static let port = (Bundle.main.object(forInfoDictionaryKey: "NepTypeAppGroup") as? String).map { $0 + ".voice" }
    static let address = URL(string: "neptype://voice")!

    enum Operation: String, Codable { case start, status, stop, cancel, take, ack, report, end }
    enum Mode: String, Codable { case mixed = "nepali_en", allNepali = "all_nepali" }
    enum Rules: String, Codable {
        case none, loanwords, digits, both
        /// From the engine's flag bits 0 and 1.
        init(flags: UInt32) {
            switch flags & 3 { case 1: self = .loanwords; case 2: self = .digits; case 3: self = .both; default: self = .none }
        }
    }
    enum Outcome: String, Codable { case kept, edited, undone, deleted, unknown }
    enum EditedShare: String, Codable {
        case zero = "0", upTo10 = "1-10%", upTo30 = "11-30%", upTo60 = "31-60%", over60 = "over 60%", unknown
    }
    /// Every value is from a list, so no word can cross in it.
    struct Report: Codable, Equatable { var outcome: Outcome, share: EditedShare, restored: Bool }

    struct Request: Codable, Equatable {
        var op: Operation
        /// The dictation, named by the keyboard.
        var id: String?
        /// start
        var mode: Mode?, rules: Rules?
        /// stop and cancel: the field, the app or the mode changed, and nobody tapped.
        var changed: Bool?
        /// take: the next phrase after this one. ack: this phrase and all before it.
        var number: Int?
        /// ack: they are in the document now, and not given up.
        var inserted: Bool?
        var report: Report?
    }

    enum Phase: String, Codable { case idle, listening, finishing, stopped }
    enum Stop: String, Codable { case person, changed, silence, noSpeech, limit, cap, interrupted, error }
    enum Failure: String, Codable { case microphone, steps, load, unsupported, busy, library }
    struct Phrase: Codable, Equatable { var number: Int, text: String }
    struct Reply: Codable, Equatable {
        var accepted = true
        /// A session is on, or is being started.
        var session = false, starting = false
        var phase = Phase.idle
        /// A phrase is being turned into text.
        var writing = false
        var speech = false
        /// 0 to 10
        var level = 0
        var partial = ""
        /// Finished phrases that wait to be taken.
        var waiting = 0
        var stop: Stop?
        /// The dictation the reply is about, also for a keyboard that iOS started again.
        var id: String?
        var phrase: Phrase?
        var failure: Failure?, code: Int32?
        /// The app counts dictations, so the keyboard may send a report.
        var counted = false
    }

    /// Tells a visible keyboard to ask again. Any app could send it, so it means nothing by itself.
    static let hint = "app.neptype.voice.changed"
    static func postHint() {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(hint as CFString), nil, nil, true)
    }
    static let hinted = Notification.Name("NepTypeVoiceHinted")
    private static let observing: Void = CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), nil, { _, _, _, _, _ in
        DispatchQueue.main.async { NotificationCenter.default.post(name: VoiceLink.hinted, object: nil) }
    }, hint as CFString, nil, .deliverImmediately)
    /// From now on `hinted` is posted for each hint.
    static func observeHints() { _ = observing }
}

/// The keyboard's end of the link.
@MainActor protocol VoiceApp: AnyObject {
    /// nil: the app is not there, or did not answer within a second.
    func send(_ request: VoiceLink.Request, _ done: @escaping @MainActor (VoiceLink.Reply?) -> Void)
}

/// Asks through the message port, one request at a time and never on the main thread.
@MainActor final class VoiceAppPort: VoiceApp {
    private final class Remote: @unchecked Sendable {
        private let name: String, limit: Double
        private var port: CFMessagePort?
        init(_ name: String, _ limit: Double) { self.name = name; self.limit = limit }
        func ask(_ request: VoiceLink.Request) -> VoiceLink.Reply? {
            if port.map({ !CFMessagePortIsValid($0) }) ?? true { port = CFMessagePortCreateRemote(nil, name as CFString) }
            guard let port, let data = try? JSONEncoder().encode(request) else { return nil }
            var answer: Unmanaged<CFData>?
            guard CFMessagePortSendRequest(port, 1, data as CFData, limit, limit, CFRunLoopMode.defaultMode.rawValue, &answer) == kCFMessagePortSuccess,
                  let data = answer?.takeRetainedValue() as Data? else { return nil }
            return try? JSONDecoder().decode(VoiceLink.Reply.self, from: data)
        }
    }
    private let queue = DispatchQueue(label: "voice link", qos: .userInitiated)
    private let remote: Remote?
    init(name: String? = VoiceLink.port, limit: Double = 1) { remote = name.map { Remote($0, limit) } }

    func send(_ request: VoiceLink.Request, _ done: @escaping @MainActor (VoiceLink.Reply?) -> Void) {
        guard let remote else { DispatchQueue.main.async { done(nil) }; return }
        queue.async {
            let reply = remote.ask(request)
            DispatchQueue.main.async { MainActor.assumeIsolated { done(reply) } }
        }
    }
}

/// The app's end: answers on the main thread while it is open.
@MainActor final class VoiceServer {
    private let name: String?
    private let answer: @MainActor (VoiceLink.Request) -> VoiceLink.Reply
    private var port: CFMessagePort?
    init(name: String? = VoiceLink.port, _ answer: @escaping @MainActor (VoiceLink.Request) -> VoiceLink.Reply) { self.name = name; self.answer = answer }

    var isOpen: Bool { port.map(CFMessagePortIsValid) ?? false }

    @discardableResult func open() -> Bool {
        if isOpen { return true }
        guard let name else { return false }
        var context = CFMessagePortContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        port = CFMessagePortCreateLocal(nil, name as CFString, { _, _, data, info in
            guard let data = data as Data?, let info, let request = try? JSONDecoder().decode(VoiceLink.Request.self, from: data) else { return nil }
            let server = Unmanaged<VoiceServer>.fromOpaque(info).takeUnretainedValue()
            let reply = MainActor.assumeIsolated { server.answer(request) }
            return (try? JSONEncoder().encode(reply)).map { Unmanaged.passRetained($0 as CFData) }
        }, &context, nil)
        guard let port else { return false }
        CFMessagePortSetDispatchQueue(port, .main)
        return true
    }
    func close() {
        if let port { CFMessagePortInvalidate(port) }
        port = nil
    }
}

/// The few values about voice typing that both programs see. None holds text or sound.
///
/// The app writes them. The keyboard reads them without Full Access, and with it writes only the stamp.
final class VoiceShared {
    private enum Key {
        static let on = "neptype.voice.on", loadFailed = "neptype.voice.loadFailed", stamp = "neptype.voice.handOff"
    }
    /// What the switch is when nobody chose: a build setting that is the same in both programs.
    static let defaultOn = (Bundle.main.object(forInfoDictionaryKey: "NepTypeVoiceDefault") as? String) != "0"
    private static let group = (Bundle.main.object(forInfoDictionaryKey: "NepTypeAppGroup") as? String).flatMap { UserDefaults(suiteName: $0) }

    private let defaults: UserDefaults?, onByDefault: Bool, now: () -> Date
    init(defaults: UserDefaults? = VoiceShared.group, onByDefault: Bool = VoiceShared.defaultOn, now: @escaping () -> Date = Date.init) {
        self.defaults = defaults; self.onByDefault = onByDefault; self.now = now
    }

    /// "Voice typing" in the app.
    var isOn: Bool {
        get { defaults?.object(forKey: Key.on) as? Bool ?? onByDefault }
        set { defaults?.set(newValue, forKey: Key.on) }
    }
    /// The model could not be loaded since the app started.
    var loadFailed: Bool {
        get { defaults?.bool(forKey: Key.loadFailed) ?? false }
        set { if newValue { defaults?.set(true, forKey: Key.loadFailed) } else { defaults?.removeObject(forKey: Key.loadFailed) } }
    }

    /// The time of the tap that opens the app, so that no other app or link can start the microphone.
    func stampHandOff() { defaults?.set(now().timeIntervalSince1970, forKey: Key.stamp) }
    func dropStamp() { defaults?.removeObject(forKey: Key.stamp) }
    /// Used once: true when the keyboard wrote it less than 30 seconds ago.
    func takeStamp() -> Bool {
        defer { dropStamp() }
        guard let stamp = defaults?.object(forKey: Key.stamp) as? Double else { return false }
        return (0..<30).contains(now().timeIntervalSince1970 - stamp)
    }

    static let modelName = "voice-model.bin"
    #if arch(arm64)
    static let architectureFits = true
    #else
    static let architectureFits = false
    #endif
    /// Whether the app around this program has the model. The keyboard is two folders inside the app.
    static func modelPresent(_ bundle: Bundle = .main) -> Bool {
        var app = bundle.bundleURL
        if app.pathExtension == "appex" { app.deleteLastPathComponent(); app.deleteLastPathComponent() }
        return FileManager.default.isReadableFile(atPath: app.appendingPathComponent(modelName).path)
    }
}
