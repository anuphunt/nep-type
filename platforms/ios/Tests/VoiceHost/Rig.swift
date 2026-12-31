import UIKit

/// A page with one or more text boxes, as the host's proxy reports it.
@MainActor final class FakeEditor: @MainActor NepTypeDocumentEditing {
    struct Box { var text = "", selection = 0..<0, traits = "default" }
    var boxes = [Box()], document: UUID? = UUID()
    /// The box the caret is in.
    var focus = 0 { didSet { if !isLate { seen = focus } } }
    /// Safari: another box is reported only after a cursor move.
    var isLate = false
    private(set) var seen = 0
    /// Offers no text at all.
    var isSilent = false
    /// Ignores deletes.
    var keepsText = false
    /// The context stops at this many letters before the caret.
    var shown = Int.max
    /// A web editor that drops the line break of an empty line when text goes in there.
    var dropsEmptyLine = false
    /// A web editor that writes other spaces than it was given.
    var rewrites: (String) -> String = { $0 }
    /// A busy web page: after an insertion the old text is reported for this many cursor moves more.
    var slow = 0
    var old: (text: String, until: Int)?
    var inserts: [String] = [], moves = 0, onRead: (() -> Void)?, onInsert: (() -> Void)?

    init(_ text: String = "") { set(text) }
    func set(_ text: String) { boxes[focus] = Box(text: text, selection: text.count..<text.count, traits: boxes[focus].traits) }
    var text: String { boxes[focus].text }
    private func part(_ box: Box, _ range: Range<Int>) -> String { String(Array(box.text)[range]) }

    var documentIdentifier: UUID? { document }
    var contextBefore: String? {
        if let old, moves <= old.until { return old.text }
        return isSilent ? nil : String(part(boxes[seen], 0..<boxes[seen].selection.lowerBound).suffix(shown))
    }
    var contextAfter: String? { isSilent ? nil : part(boxes[seen], boxes[seen].selection.upperBound..<boxes[seen].text.count) }
    var hasText: Bool { isSilent || !boxes[seen].text.isEmpty }
    var hasSelection: Bool { !boxes[seen].selection.isEmpty }
    var selectedText: String? { hasSelection ? part(boxes[seen], boxes[seen].selection) : nil }
    var markedText: String? { "" }
    func setMarkedText(_ text: String, selectedRange: NSRange) {}
    func unmarkText() {}
    func insertText(_ text: String) {
        if slow > 0 { old = (contextBefore ?? "", moves + slow) }
        onInsert?()
        inserts.append(text)
        var range = boxes[focus].selection
        if dropsEmptyLine, part(boxes[focus], 0..<range.lowerBound).last == "\n" { range = range.lowerBound - 1..<range.upperBound }
        replace(range, rewrites(text))
    }
    private func replace(_ range: Range<Int>, _ text: String) {
        var letters = Array(boxes[focus].text)
        letters.replaceSubrange(range, with: Array(text))
        let before = String(letters.prefix(range.lowerBound + text.count))
        boxes[focus].text = String(letters)
        boxes[focus].selection = before.count..<before.count
    }
    /// Like iOS, a letter with Nepali signs goes in pieces, the last sign first.
    func deleteBackward() {
        if keepsText { return }
        let range = boxes[focus].selection
        if !range.isEmpty { replace(range, ""); return }
        guard range.lowerBound > 0 else { return }
        let last = range.lowerBound - 1..<range.lowerBound, letter = part(boxes[focus], last).unicodeScalars
        replace(last, letter.allSatisfy { (0x900...0x97F).contains($0.value) } ? String(String.UnicodeScalarView(letter.dropLast())) : "")
    }
    /// A move past the end is refused, but the host reads the box again.
    func adjustTextPosition(byCharacterOffset offset: Int) { moves += 1; seen = focus }
}

@MainActor final class FakeKeyboardHost: VoiceKeyboardHost {
    let editor: FakeEditor
    var fits = true, access = true, language = TypingLanguage.nepali, flags: UInt32 = 3
    var opened: [URL] = [], opens = true, taps = 0, composed = 0
    weak var voice: VoiceKeyboard?
    init(_ editor: FakeEditor) { self.editor = editor }
    var voiceEditor: NepTypeDocumentEditing { editor }
    var voiceFieldFits: Bool { fits }
    var voiceTraits: String { editor.boxes[editor.seen].traits }
    var voiceFullAccess: Bool { access }
    var voiceLanguage: TypingLanguage { language }
    var voiceFlags: UInt32 { flags }
    func voiceWillListen() { composed += 1 }
    func voiceEdit(_ change: () -> Void) { change() }
    func voiceDidEdit() {}
    func voiceChanged() {}
    func voiceOpenApp(_ url: URL, _ done: @escaping @MainActor (Bool) -> Void) { opened.append(url); done(opens) }
    func voiceTap() { taps += 1 }
}

@MainActor final class FakeSurroundings: VoiceSurroundings {
    var port: (@MainActor (VoiceLink.Request) -> VoiceLink.Reply)?, expired: (@MainActor () -> Void)?
    var activity = false, activities = 0, hints = 0, countsUse = true, events: [[String: String]] = [], opensPort = true
    func openPort(_ answer: @escaping @MainActor (VoiceLink.Request) -> VoiceLink.Reply) -> Bool { if opensPort { port = answer }; return opensPort }
    func closePort() { port = nil }
    func keepRunning(_ expired: @escaping @MainActor () -> Void) { self.expired = expired }
    func stopRunning() { expired = nil }
    /// iOS's own Live Activities, which are off in this host.
    var system: AppSurroundings?
    func showActivity(_ on: Bool) { activity = on; if on { activities += 1 }; system?.showActivity(on) }
    func hint() { hints += 1; NotificationCenter.default.post(name: VoiceLink.hinted, object: nil) }
    func count(_ fields: [String: String]) { events.append(fields) }
}

/// The keyboard's link to a session in the same program. Everything goes through JSON, as in the port.
@MainActor final class FakeLink: VoiceApp {
    let surroundings: FakeSurroundings, schedule: FakeSchedule
    var sent: [VoiceLink.Request] = [], isDead = false
    /// The app does it, but its answer does not arrive.
    var losesReply: ((VoiceLink.Request) -> Bool)?
    init(_ surroundings: FakeSurroundings, _ schedule: FakeSchedule) { self.surroundings = surroundings; self.schedule = schedule }
    func send(_ request: VoiceLink.Request, _ done: @escaping @MainActor (VoiceLink.Reply?) -> Void) {
        sent.append(request)
        let request = try! JSONDecoder().decode(VoiceLink.Request.self, from: JSONEncoder().encode(request))
        schedule.main { [self] in
            guard !isDead, let port = surroundings.port else { done(nil); return }
            let reply = try! JSONDecoder().decode(VoiceLink.Reply.self, from: JSONEncoder().encode(port(request)))
            done(losesReply?(request) == true ? nil : reply)
        }
    }
    func count(_ op: VoiceLink.Operation) -> Int { sent.filter { $0.op == op }.count }
}

/// The app and one keyboard, with made-up time, sound and recognition.
@MainActor final class Rig {
    static var number = 0
    let schedule = FakeSchedule(), library = FakeLibrary(), capture = FakeCapture(), permission = FakePermission(), surroundings = FakeSurroundings()
    let group: UserDefaults, own: UserDefaults, appOwn: UserDefaults, groupName: String, ownName: String, appName: String
    let shared: VoiceShared, model: VoiceModel, session: VoiceSessionModel, link: FakeLink, editor: FakeEditor, host: FakeKeyboardHost
    private(set) var keyboard: VoiceKeyboard
    private final class Unloads: @unchecked Sendable { let lock = NSLock(); var count = 0 }
    private let unloads = Unloads()
    var unloadCount: Int { unloads.lock.withLock { unloads.count } }

    init(_ text: String = "", supported: Bool = true, installed: Bool = true) {
        Self.number += 1
        func defaults(_ name: String) -> (UserDefaults, String) {
            let suite = "voicehost.\(name).\(Rig.number)", made = UserDefaults(suiteName: suite)!
            made.removePersistentDomain(forName: suite)
            return (made, suite)
        }
        (group, groupName) = defaults("group"); (own, ownName) = defaults("own"); (appOwn, appName) = defaults("app")
        let time = schedule, date = { MainActor.assumeIsolated { Date(timeIntervalSince1970: 1_800_000_000 + time.now) } }
        shared = VoiceShared(defaults: group, onByDefault: true, now: date)
        let unloads = unloads
        model = VoiceModel(library: library, isSupported: supported, identifier: "fixture-model@" + String(repeating: "a", count: 40), schedule: schedule,
                           shared: shared, clock: { time.now }) { unloads.lock.withLock { unloads.count += 1 } }
        session = VoiceSessionModel(model: model, capture: capture, permission: permission, surroundings: surroundings, defaults: appOwn)
        link = FakeLink(surroundings, schedule)
        editor = FakeEditor(text)
        host = FakeKeyboardHost(editor)
        VoiceKeyboard.testForget()
        keyboard = VoiceKeyboard(app: link, shared: shared, defaults: own, schedule: schedule, installed: installed, clock: { time.now }, date: date)
        keyboard.host = host
        keyboard.appeared()
        settle()
    }
    /// iOS ended the keyboard and started it again.
    func restartKeyboard() { VoiceKeyboard.testForget(); newKeyboard() }
    /// iOS made a new keyboard object in the same program, as it does after a trip to the app.
    func newKeyboard() {
        let time = schedule
        keyboard = VoiceKeyboard(app: link, shared: shared, defaults: own, schedule: schedule, installed: true, clock: { time.now },
                                 date: { MainActor.assumeIsolated { Date(timeIntervalSince1970: 1_800_000_000 + time.now) } })
        keyboard.host = host
        keyboard.appeared()
        settle()
    }
    func settle() { schedule.settle() }
    func wait(_ seconds: Double) { schedule.advance(seconds) }

    func startSession() { session.start(); settle() }
    /// A session is on and the keyboard listens.
    func listen() { if !session.isOn { startSession() }; keyboard.tapped(); wait(0.5) }
    /// One spoken phrase with its text, up to the insertion.
    func say(_ text: String, status: String = "ok") { speak(text, status: status); wait(2) }
    func speak(_ text: String, status: String = "ok") {
        library.script(text: text, status: status)
        capture.hear(1, seconds: 0.5)
        capture.hear(2)
        settle()
    }
    var isListening: Bool { if case .listening = keyboard.panel { return true }; return false }
    var message: String? { if case .message(let text) = keyboard.panel { return text }; return nil }
    /// Everything both programs stored.
    var stored: String { [groupName, ownName, appName].map { "\(UserDefaults(suiteName: $0)!.persistentDomain(forName: $0) ?? [:])" }.joined() }
}
