import UIKit

/// What voice typing needs from the keyboard around it.
@MainActor protocol VoiceKeyboardHost: AnyObject {
    var voiceEditor: NepTypeDocumentEditing { get }
    /// The field is one for voice typing, whatever the typing mode is.
    var voiceFieldFits: Bool { get }
    /// The field's traits as one text, to compare.
    var voiceTraits: String { get }
    var voiceFullAccess: Bool { get }
    var voiceLanguage: TypingLanguage { get }
    var voiceFlags: UInt32 { get }
    /// Leaves a word being typed as it is.
    func voiceWillListen()
    func voiceEdit(_ change: () -> Void)
    /// Text went in or out without the keys.
    func voiceDidEdit()
    /// The key, the panel or the bar has something else to show.
    func voiceChanged()
    func voiceOpenApp(_ url: URL, _ done: @escaping @MainActor (Bool) -> Void)
    func voiceTap()
}

/// Voice typing as the keyboard sees it: the app listens and recognises, and this asks it, checks
/// the field and inserts each phrase.
@MainActor final class VoiceKeyboard {
    struct Listening: Equatable { var level = 0, words = "", writing = false }
    enum Panel: Equatable { case none, needsAccess(steps: Bool), opening, swipeBack, openFailed, listening(Listening), message(String) }
    enum Bar: Equatable { case none, held, undo(asHeard: String?), hint(String) }

    enum Text {
        static let key = "Voice typing, Beta"
        static let accessTitle = "Turn on Full Access to use voice typing (Beta)"
        static let needsAccess = "In Settings, tap Keyboards, then Allow Full Access. Your voice stays on this device."
        static let accessSteps = "Open the Settings app → Apps → NepType → Keyboards → Allow Full Access."
        static let opening = "Opening NepType to turn on the microphone…"
        static let swipeBack = "Swipe back here when the microphone is on."
        /// Where nothing can be swiped: an iPhone with a home button.
        static let comeBack = "Come back here when the microphone is on."
        static let openFailed = "Open the NepType app and tap Start voice typing"
        static let nothingHeard = "Didn’t hear anything"
        static let stopped = "Voice typing stopped. Tap the microphone to start again"
        static let unavailable = "Voice typing isn’t available right now"
        static let writing = "Writing…"
        static let insert = "Insert dictation"
        static let hintBelow = "For English dictation, use the microphone below the keyboard"
        static let hintApple = "For English dictation, use the microphone on Apple's keyboard"
    }

    static let poll = 0.2, handOffTime = 180.0, fieldWait = 1.5, messageTime = 4.0, watchTime = 60.0
    /// As long as the app holds text.
    static let holdTime = 300.0
    /// How long iOS needs to report the real text after the refused cursor move.
    static let rereadTime = 0.35
    private static let noteTime = "voiceHandOffTime", noteDocument = "voiceHandOffDocument"
    private static let dictatedKey = "voiceDictated", hintShownKey = "voiceEnglishHintShown"

    private struct Context: Equatable { var before: String?, after: String? }
    private struct Inserted { var text: String, asHeard: String?, replaced: String? }
    private struct Place { var time: Double, traits: String, context: Context }
    private final class Dictation {
        let id: String, document: UUID, traits: String
        var known: Context?, inserted: [Inserted] = []
        /// The host has reported text here, so no text at all means another field.
        var reports = false
        /// What the person changed in the inserted text while this one ran.
        var changed: (outcome: VoiceLink.Outcome, share: VoiceLink.EditedShare)?
        var busy = true, taken = 0, silentSince: Double?, writingSince: Double?, missingSince: Double?
        init(id: String, document: UUID, traits: String) { self.id = id; self.document = document; self.traits = traits }
    }
    /// What the last dictation inserted, for Undo and for the report.
    private struct Written { var id: String, document: UUID?, phrases: [Inserted], all: [Inserted], deletes = 0, restored = false, counted: Bool
        var changed: (outcome: VoiceLink.Outcome, share: VoiceLink.EditedShare)? }

    weak var host: VoiceKeyboardHost?
    private let app: VoiceApp, shared: VoiceShared, defaults: UserDefaults, schedule: VoiceSchedule, clock: @MainActor () -> Double, date: () -> Date
    private let installed: Bool
    /// iOS draws its own microphone below the keyboard.
    var systemMicrophoneBelow = true

    private(set) var panel = Panel.none { didSet { if panel != oldValue { host?.voiceChanged() } } }
    private(set) var bar = Bar.none { didSet { if bar != oldValue { host?.voiceChanged() } } }
    private(set) var sessionOn = false { didSet { if sessionOn != oldValue { host?.voiceChanged() } } }
    private var switchedOn = false, failed = false, visible = false
    private var dictation: Dictation?, written: Written?, held: String?
    /// The field at the tap that opened the app. In memory only, and for the whole program: iOS
    /// makes a new keyboard object when the person comes back.
    private static var place: Place?
    /// The keyboard was hidden, or its app was behind another, since the tap.
    private var away = false
    /// Answers and timers of an earlier step are ignored.
    private var step = 0
    /// The step whose start the app has not answered.
    private var starting: Int?
    private var erasing = false
    /// When the keyboard went away while listening. A session that ends after that, as it does when
    /// the phone locks, has lost the last words, and the person is told on return, also by a new keyboard object.
    private static var left: Date?
    /// As if iOS had ended the program.
    static func testForget() { (place, left) = (nil, nil) }

    init(app: VoiceApp, shared: VoiceShared = VoiceShared(), defaults: UserDefaults = .standard, schedule: VoiceSchedule = VoiceTime(),
         installed: Bool = VoiceShared.architectureFits && VoiceShared.modelPresent(),
         clock: @escaping @MainActor () -> Double = { ProcessInfo.processInfo.systemUptime }, date: @escaping () -> Date = Date.init) {
        self.app = app; self.shared = shared; self.defaults = defaults; self.schedule = schedule; self.installed = installed; self.clock = clock; self.date = date
        refreshSwitch()
        VoiceLink.observeHints()
        NotificationCenter.default.addObserver(forName: VoiceLink.hinted, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.hinted() }
        }
    }

    // MARK: What the keyboard shows

    /// Voice typing can be used on this phone and is on in the app.
    var isAvailable: Bool { installed && switchedOn && !failed }
    var offersKey: Bool { isAvailable && host.map { $0.voiceFieldFits && $0.voiceLanguage != .english } ?? false }
    var isListening: Bool { dictation != nil }
    private func refreshSwitch() { switchedOn = installed && shared.isOn && !shared.loadFailed }

    // MARK: From the keyboard

    func appeared() {
        visible = true
        failed = false
        refreshSwitch()
        guard isAvailable, host?.voiceFullAccess == true else { Self.place = nil; return }
        if noteAge != nil { resume() } else if offersKey { refresh(returned: true) }
        offerHint()
    }

    func disappeared() {
        visible = false
        away = true
        fieldLeft()
        if case .message = panel { panel = .none }
        if case .hint = bar { bar = .none }
        dropWritten(seen: false)
    }

    /// The app that shows the keyboard went behind another one, or came back.
    func hostLeft() { if panel != .none { away = true }; fieldLeft() }
    func hostReturned() {
        guard visible, host?.voiceFullAccess == true else { return }
        if away, noteAge != nil { resume() } else if Self.left != nil, offersKey { refresh(returned: true) }
    }

    /// The caret, the text or the field may have changed, without this keyboard doing it.
    func fieldChanged() {
        guard let host else { return }
        if dictation != nil {
            checkField()
            seeChange()
        } else if case .undo = bar {
            bar = .none
        }
        if let written, host.voiceEditor.documentIdentifier != written.document { dropWritten(seen: false) }
        if case .held = bar, !offersKey { bar = .none }
        if !offersKey, dictation == nil, panel != .none { giveUpHandOff() }
        offerHint()
    }

    func modeChanged() {
        if dictation != nil { checkField() }
        if !offersKey, dictation == nil, panel != .none { giveUpHandOff() }
        if case .held = bar { bar = .none }
        if dictation == nil, visible, offersKey, host?.voiceFullAccess == true { refresh() }
        offerHint()
    }

    /// Any key of the keyboard except the microphone.
    func keyPressed(delete: Bool = false) {
        deleteNote()
        if delete { written?.deletes += 1 }
        typed()
    }
    /// The keyboard wrote something itself, also for a suggestion or a VoiceOver activation.
    func typed() {
        switch bar {
        case .undo, .hint: bar = .none
        default: break
        }
    }

    // MARK: The microphone key

    func tapped() {
        guard let host, offersKey, starting != step else { return }
        switch panel {
        case .listening: done(); return
        case .none, .message: break
        default: return
        }
        dropWritten(seen: true)
        bar = .none
        guard host.voiceFullAccess else { panel = .needsAccess(steps: false); return }
        begin(opensApp: true)
    }

    func done() {
        guard let dictation else { return }
        app.send(.init(op: .stop, id: dictation.id)) { _ in }
    }

    func cancel() {
        if let dictation {
            app.send(.init(op: .cancel, id: dictation.id)) { _ in }
            stopListening(.none)
        } else {
            giveUpHandOff()
        }
    }

    /// iOS did not open Settings.
    func showAccessSteps() { if case .needsAccess = panel { panel = .needsAccess(steps: true) } }
    func dismissPanel() { if dictation == nil { step += 1; panel = .none } }

    func endSession() {
        app.send(.init(op: .end)) { [weak self] _ in self?.sessionOn = false }
    }

    // MARK: Opening the app and coming back

    private var noteAge: Double? {
        guard let time = defaults.object(forKey: Self.noteTime) as? Double else { return nil }
        let age = date().timeIntervalSince1970 - time
        if (0..<Self.handOffTime).contains(age) { return age }
        deleteNote()
        return nil
    }
    private func deleteNote() {
        guard defaults.object(forKey: Self.noteTime) != nil || Self.place != nil else { return }
        defaults.removeObject(forKey: Self.noteTime)
        defaults.removeObject(forKey: Self.noteDocument)
        Self.place = nil
    }
    private func giveUpHandOff() {
        step += 1
        deleteNote()
        if host?.voiceFullAccess == true { shared.dropStamp() }
        panel = .none
    }

    private func openApp() {
        guard let host else { return }
        step += 1
        let mine = step, editor = host.voiceEditor
        away = false
        shared.stampHandOff()
        let time = date().timeIntervalSince1970
        defaults.set(time, forKey: Self.noteTime)
        defaults.set(editor.documentIdentifier?.uuidString, forKey: Self.noteDocument)
        Self.place = Place(time: time, traits: host.voiceTraits, context: read())
        panel = .opening
        host.voiceOpenApp(VoiceLink.address) { [weak self] opened in
            guard let self, self.step == mine else { return }
            if opened { self.panel = .swipeBack } else {
                self.shared.dropStamp()
                self.deleteNote()
                self.panel = .openFailed
            }
        }
        _ = schedule.after(Self.handOffTime) { [weak self] in
            // Also when this keyboard object is gone.
            if Self.place?.time == time { Self.place = nil }
            if let self, self.step == mine { self.giveUpHandOff() }
        }
    }

    /// Back within three minutes of the tap.
    private func resume() {
        guard dictation == nil else { return }
        guard offersKey else { deleteNote(); panel = .none; return }
        step += 1
        panel = .swipeBack
        askSession(step)
    }
    private func askSession(_ mine: Int) {
        app.send(.init(op: .status)) { [weak self] reply in
            guard let self, self.step == mine else { return }
            guard self.noteAge != nil else { self.panel = .none; return }
            if let reply, reply.session {
                self.sessionOn = true
                self.waitForField(mine, until: self.clock() + Self.fieldWait) { self.isSameField } then: { same in
                    guard same else { self.giveUpHandOff(); return }
                    self.deleteNote()
                    self.begin(opensApp: false)
                }
            } else if reply?.starting == true {
                _ = self.schedule.after(0.3) { [weak self] in if let self, self.step == mine { self.askSession(mine) } }
            } else {
                self.deleteNote()
                // The first steps in the app are not finished: the next tap opens it again.
                if reply?.failure == .steps { self.panel = .none } else { self.fail(reply?.failure) }
            }
        }
    }

    private var isSameField: Bool {
        guard let host, let document = host.voiceEditor.documentIdentifier else { return false }
        if document.uuidString == defaults.string(forKey: Self.noteDocument) { return true }
        // iOS gives a Safari field a new identifier. Only a keyboard that kept running can tell more.
        guard let place = Self.place else { return false }
        return place.traits == host.voiceTraits && place.context == read()
    }

    /// iOS may report the field late, or not say yet which one it is.
    private func waitForField(_ mine: Int, until limit: Double, _ fits: @escaping @MainActor () -> Bool, then: @escaping @MainActor (Bool) -> Void) {
        guard step == mine else { return }
        if fits() { then(true); return }
        guard clock() < limit else { then(false); return }
        _ = schedule.after(0.1) { [weak self] in self?.waitForField(mine, until: limit, fits, then: then) }
    }

    // MARK: Starting

    private func begin(opensApp: Bool) {
        step += 1
        let mine = step
        starting = mine
        waitForField(mine, until: clock() + Self.fieldWait) { [weak self] in self?.host?.voiceEditor.documentIdentifier != nil } then: { [weak self] found in
            guard let self, let host = self.host, found, self.offersKey, let document = host.voiceEditor.documentIdentifier else { self?.starting = nil; self?.panel = .none; return }
            let id = UUID().uuidString, flags = host.voiceFlags
            let mode: VoiceLink.Mode = host.voiceLanguage == .allNepali ? .allNepali : .mixed
            self.app.send(.init(op: .start, id: id, mode: mode, rules: .init(flags: flags))) { reply in
                guard self.step == mine else {
                    // The person gave up meanwhile.
                    if reply?.accepted == true { self.app.send(.init(op: .cancel, id: id)) { _ in } }
                    return
                }
                self.starting = nil
                if let reply, reply.accepted { self.listen(id, document); return }
                switch reply?.failure {
                case .busy, .load, .unsupported: self.fail(reply?.failure)
                default: if opensApp { self.openApp() } else { self.fail(nil) }
                }
            }
        }
    }

    private func fail(_ why: VoiceLink.Failure?) {
        if why == .load || why == .unsupported { failed = true }
        say(Text.unavailable)
    }

    private func say(_ text: String) {
        step += 1
        let mine = step
        panel = .message(text)
        _ = schedule.after(Self.messageTime) { [weak self] in if let self, self.step == mine { self.dismissPanel() } }
    }

    private func listen(_ id: String, _ document: UUID) {
        guard let host else { return }
        host.voiceWillListen()
        let dictation = Dictation(id: id, document: document, traits: host.voiceTraits)
        self.dictation = dictation
        sessionOn = true
        held = nil
        Self.left = nil
        bar = .none
        panel = .listening(Listening())
        host.voiceTap()
        reread { [weak self] context in
            guard let self, self.dictation === dictation else { return }
            self.learn(context, dictation)
            dictation.busy = false
        }
        ask(dictation)
    }

    // MARK: Listening

    private func ask(_ dictation: Dictation) {
        guard self.dictation === dictation else { return }
        app.send(.init(op: .status, id: dictation.id)) { [weak self] reply in
            guard let self, self.dictation === dictation else { return }
            self.heard(reply, dictation)
            _ = self.schedule.after(Self.poll) { [weak self] in self?.ask(dictation) }
        }
    }

    private func heard(_ reply: VoiceLink.Reply?, _ dictation: Dictation) {
        guard let reply else {
            // iOS stopped the app, or it is too busy to answer.
            dictation.silentSince = dictation.silentSince ?? clock()
            if clock() - dictation.silentSince! >= 2 { sessionOn = false; stopListening(.message(Text.stopped)) }
            return
        }
        dictation.silentSince = nil
        guard reply.id == dictation.id else { stopListening(.message(Text.stopped)); return }
        counted = reply.counted
        checkField()
        guard self.dictation === dictation else { return }
        sessionOn = reply.session
        panel = .listening(Listening(level: reply.level, words: reply.partial, writing: reply.writing || reply.phase != .listening))
        if reply.writing {
            dictation.writingSince = dictation.writingSince ?? clock()
            // The app gives up first; this is for an app that does not.
            if clock() - dictation.writingSince! > 21 {
                app.send(.init(op: .cancel, id: dictation.id)) { _ in }
                stopListening(.message(Text.unavailable))
                return
            }
        } else { dictation.writingSince = nil }
        guard !dictation.busy else { return }
        if reply.waiting > 0 { insertNext(dictation, over: reply.phase == .stopped); return }
        guard reply.phase == .stopped else { return }
        switch reply.stop {
        case .silence, .noSpeech: stopListening(dictation.inserted.isEmpty ? .message(Text.nothingHeard) : .none)
        case .limit, .cap: stopListening(.message(Text.stopped))
        case .error: stopListening(.message(Text.unavailable))
        default: stopListening(.none)
        }
    }
    private var counted = false

    /// The field is no longer one for voice typing, or it is another one.
    private func checkField() {
        guard let host, let dictation else { return }
        if !offersKey {
            app.send(.init(op: .cancel, id: dictation.id, changed: true)) { _ in }
            stopListening(.none)
        } else if let document = host.voiceEditor.documentIdentifier, document != dictation.document || host.voiceTraits != dictation.traits {
            leaveField(dictation)
        }
    }
    /// The phrase being spoken is finished and held by the app.
    private func leaveField(_ dictation: Dictation) {
        app.send(.init(op: .stop, id: dictation.id, changed: true)) { _ in }
        stopListening(.none)
        // Undo is for the field that was left.
        dropWritten(seen: false)
        if visible { refresh() }
    }
    private func fieldLeft() {
        if let dictation { Self.left = date(); leaveField(dictation) }
        // A start that is not answered yet must not listen unseen. begin() cancels it in the app.
        if starting != nil, starting == step { step += 1; starting = nil; panel = .none }
    }

    private func stopListening(_ next: Panel) {
        guard let dictation else { return }
        self.dictation = nil
        refreshSwitch()
        step += 1
        if case .message(let text) = next { say(text) } else { panel = next }
        guard !dictation.inserted.isEmpty else { return }
        wrote(dictation.id, dictation.document, dictation.inserted)
        written?.changed = dictation.changed
    }

    /// Only for the report: another box can end in the same letters, so nothing is inserted because of it.
    private func seeChange() {
        // Right after an insertion the host's text is a guess.
        guard let dictation, !dictation.busy, !dictation.inserted.isEmpty else { return }
        let all = dictation.inserted.map(\.text).joined(), before = host?.voiceEditor.contextBefore, after = host?.voiceEditor.contextAfter ?? ""
        let result = Self.judge(all, left: all, deletes: 1, before: before)
        switch result.0 {
        case .edited:
            // With the rest right after the cursor, only the cursor moved.
            if !after.isEmpty, let count = Self.start(of: all, before), Self.agree(String(all.dropFirst(count)), after, end: false) { break }
            dictation.changed = result
        case .kept: dictation.changed = nil
        default: break
        }
    }

    // MARK: Inserting

    /// In Safari a tap on another box of the page tells the keyboard nothing. A cursor move that
    /// cannot be carried out leaves the cursor and makes iOS read the field again. This is the only
    /// place that does it: whether every iOS version behaves like this, only a phone can show.
    private func reread(_ then: @escaping @MainActor (Context) -> Void) {
        guard let host else { return }
        // The move could drop a selection.
        if host.voiceEditor.hasSelection { then(read()); return }
        host.voiceEdit { host.voiceEditor.adjustTextPosition(byCharacterOffset: 1_000_000) }
        _ = schedule.after(Self.rereadTime) { [weak self] in if let self { then(self.read()) } }
    }
    /// A busy web page answers late, with its text from before the insertion. A field that was left
    /// goes on not agreeing.
    private func reread(_ dictation: Dictation, until end: Double, _ agrees: @escaping @MainActor (Context) -> Bool, _ then: @escaping @MainActor (Context?) -> Void) {
        reread { [weak self] context in
            guard let self, self.dictation === dictation else { return }
            if agrees(context) { then(context); return }
            guard self.clock() < end else { then(nil); return }
            _ = self.schedule.after(Self.poll) { [weak self] in
                guard let self, self.dictation === dictation else { return }
                self.reread(dictation, until: end, agrees, then)
            }
        }
    }
    private func read() -> Context { Context(before: host?.voiceEditor.contextBefore, after: host?.voiceEditor.contextAfter) }

    private func learn(_ context: Context, _ dictation: Dictation) {
        dictation.known = context
        if context.before != nil || context.after != nil { dictation.reports = true }
    }

    /// To compare only: web editors turn a no-break space, as before "।", into an ordinary one, or the other way.
    private static func letters(_ text: String) -> [Unicode.Scalar] { text.unicodeScalars.map { $0 == "\u{A0}" ? " " : $0 } }
    private static func plain(_ text: String) -> String { String(String.UnicodeScalarView(letters(text))) }

    /// Hosts report more or less of the same text, so only the shorter part is compared.
    static func agree(_ a: String?, _ b: String?, end: Bool) -> Bool {
        let a = a ?? "", b = b ?? ""
        if a.isEmpty || b.isEmpty { return a.isEmpty && b.isEmpty }
        let x = letters(a), y = letters(b), count = min(x.count, y.count)
        return end ? x.suffix(count).elementsEqual(y.suffix(count)) : x.prefix(count).elementsEqual(y.prefix(count))
    }

    private func insertNext(_ dictation: Dictation, over: Bool) {
        guard let host else { return }
        guard host.voiceEditor.documentIdentifier != nil else {
            // Not another field by itself. After the end it is given a moment, then the app holds the text.
            dictation.missingSince = dictation.missingSince ?? clock()
            if over, clock() - dictation.missingSince! > Self.fieldWait { leaveField(dictation) }
            return
        }
        dictation.missingSince = nil
        dictation.busy = true
        reread(dictation, until: clock() + Self.fieldWait) { context in
            guard let known = dictation.known else { return false }
            return Self.agree(known.before, context.before, end: true) && Self.agree(known.after, context.after, end: false)
        } _: { [weak self] context in
            guard let self else { return }
            self.checkField()
            guard self.dictation === dictation else { return }
            guard context != nil else { self.leaveField(dictation); return }
            self.app.send(.init(op: .take, id: dictation.id, number: dictation.taken)) { reply in
                guard self.dictation === dictation else { return }
                guard let phrase = reply?.phrase else { dictation.busy = false; return }
                self.checkField()
                guard self.dictation === dictation else { return }
                self.insert(phrase, dictation)
            }
        }
    }

    private func insert(_ phrase: VoiceLink.Phrase, _ dictation: Dictation) {
        guard let host else { return }
        let context = read(), replaced = host.voiceEditor.hasSelection ? host.voiceEditor.selectedText : nil
        let (text, asHeard) = convert(phrase.text, before: context.before ?? "", after: context.after ?? "")
        if !text.isEmpty {
            host.voiceEdit { host.voiceEditor.insertText(text) }
            host.voiceDidEdit()
            dictation.inserted.append(Inserted(text: text, asHeard: asHeard, replaced: replaced))
            defaults.set(true, forKey: Self.dictatedKey)
        }
        dictation.taken = phrase.number
        app.send(.init(op: .ack, id: dictation.id, number: phrase.number, inserted: !text.isEmpty)) { _ in }
        if read().before != nil { dictation.reports = true }
        // The whole text, not only the phrase: it would also end the text of another box it went into.
        // A web editor can drop the line break of an empty line.
        func flat(_ text: String?) -> String { (text ?? "").filter { !$0.isNewline } }
        reread(dictation, until: clock() + Self.fieldWait) { now in
            let silent = (now.before ?? "").isEmpty && !dictation.reports
            return text.isEmpty || silent || Self.agree(flat(context.before) + flat(text), flat(now.before), end: true) && Self.agree(flat(context.after), flat(now.after), end: false)
        } _: { [weak self] context in
            guard let self else { return }
            guard let context else { self.leaveField(dictation); return }
            self.learn(context, dictation)
            dictation.busy = false
        }
    }

    private func convert(_ transcript: String, before: String, after: String) -> (text: String, asHeard: String?) {
        guard let host else { return ("", nil) }
        switch VoiceText.convert(transcript, before: before, after: after, mode: host.voiceLanguage, flags: host.voiceFlags) {
        case .insert(let text, let asHeard): return (text, asHeard)
        case .none: return (transcript.allSatisfy(\.isWhitespace) ? "" : transcript, nil)
        }
    }

    // MARK: Text that could not be inserted

    private func hinted() {
        // The phrase being spoken is still written when voice typing is switched off beside it, on an iPad.
        guard dictation == nil else { return }
        refreshSwitch()
        host?.voiceChanged()
        if visible, offersKey, host?.voiceFullAccess == true { refresh() }
    }

    /// Is a session on, and does the app hold text?
    private func refresh(returned: Bool = false) {
        let mine = step
        var wasCut = false
        if returned, let time = Self.left { Self.left = nil; wasCut = date().timeIntervalSince(time) < Self.holdTime }
        app.send(.init(op: .status)) { [weak self] reply in
            guard let self, self.dictation == nil, self.visible else { return }
            self.sessionOn = reply?.session ?? false
            if wasCut, !self.sessionOn, self.step == mine, self.starting != mine { self.say(Text.stopped) }
            guard let reply, reply.session, reply.id != nil, self.offersKey else {
                if self.bar == .held { self.bar = .none }
                self.held = nil
                return
            }
            if reply.phase == .stopped {
                self.held = reply.waiting > 0 ? reply.id : nil
                if self.held != nil, self.bar == .none || self.bar == .held { self.bar = .held } else if self.bar == .held { self.bar = .none }
                guard self.held != nil else { return }
            }
            // Still writing, or shown until it is too old.
            let wait = reply.phase == .stopped ? 10.0 : 0.5, id = reply.id
            _ = self.schedule.after(wait) { [weak self] in
                guard let self, self.visible, self.dictation == nil, self.held == id || reply.phase != .stopped else { return }
                self.refresh()
            }
        }
    }

    func insertHeld() {
        guard let host, let id = held, bar == .held, offersKey, let document = host.voiceEditor.documentIdentifier else { return }
        bar = .none
        held = nil
        host.voiceWillListen()
        dropWritten(seen: true)
        let context = read(), traits = host.voiceTraits
        var all = "", last = 0
        func next() {
            app.send(.init(op: .take, id: id, number: last)) { [weak self] reply in
                guard let self else { return }
                if let reply { self.counted = reply.counted }
                guard host.voiceEditor.documentIdentifier == document, host.voiceTraits == traits, self.offersKey, self.dictation == nil else { self.refresh(); return }
                if let phrase = reply?.phrase {
                    all += self.convert(phrase.text, before: (context.before ?? "") + all, after: context.after ?? "").text
                    last = phrase.number
                    next()
                    return
                }
                guard reply != nil, !all.isEmpty else { self.refresh(); return }
                let replaced = host.voiceEditor.hasSelection ? host.voiceEditor.selectedText : nil
                host.voiceEdit { host.voiceEditor.insertText(all) }
                host.voiceDidEdit()
                self.defaults.set(true, forKey: Self.dictatedKey)
                self.app.send(.init(op: .ack, id: id, number: last, inserted: true)) { _ in }
                self.wrote(id, document, [Inserted(text: all, asHeard: nil, replaced: replaced)])
            }
        }
        next()
    }
    func dismissHeld() {
        guard let id = held else { return }
        app.send(.init(op: .ack, id: id, number: Int.max, inserted: false)) { _ in }
        held = nil
        if bar == .held { bar = .none }
    }

    // MARK: Undo

    private func wrote(_ id: String, _ document: UUID, _ phrases: [Inserted]) {
        written = Written(id: id, document: document, phrases: phrases, all: phrases, counted: counted)
        bar = .undo(asHeard: phrases.last?.asHeard)
        _ = schedule.after(Self.watchTime) { [weak self] in if self?.written?.id == id { self?.report() } }
    }

    func undo() {
        guard let phrase = written?.phrases.last, !erasing else { return }
        erase(phrase.text) { [weak self] gone in
            guard let self, gone, self.written != nil else { self?.bar = .none; return }
            if let replaced = phrase.replaced { self.write(replaced) }
            self.written?.phrases.removeLast()
            let left = self.written?.phrases.last
            self.bar = left == nil ? .none : .undo(asHeard: nil)
        }
    }

    /// The transcript's own words in place of the phrase.
    func useAsHeard() {
        guard case .undo(let words?) = bar, let phrase = written?.phrases.last, !erasing else { return }
        erase(phrase.text) { [weak self] gone in
            guard let self, gone, var next = self.written else { self?.bar = .none; return }
            self.write(words)
            next.phrases[next.phrases.count - 1] = Inserted(text: words, asHeard: nil, replaced: phrase.replaced)
            next.all = next.phrases
            next.restored = true
            self.written = next
            self.bar = .undo(asHeard: nil)
        }
    }
    private func write(_ text: String) {
        guard let host else { return }
        host.voiceEdit { host.voiceEditor.insertText(text) }
        host.voiceDidEdit()
    }

    /// Whether the text before the caret ends in `text`, as far as the host shows it.
    static func endsIn(_ text: String, _ before: String?) -> Bool {
        guard let before, !before.isEmpty, agree(text, before, end: true) else { return false }
        return min(text.count, before.count) >= min(8, text.count)
    }

    /// The proxy removes Nepali letters in pieces and reports a guess right after an edit. So this
    /// deletes as many times as there are letters left, which cannot reach past the phrase, waits
    /// until the host's text is steady and sees how much is left.
    private func erase(_ text: String, _ done: @escaping @MainActor (Bool) -> Void) {
        guard let host, let document = written?.document, host.voiceEditor.documentIdentifier == document, !host.voiceEditor.hasSelection,
              Self.endsIn(text, host.voiceEditor.contextBefore) else { done(false); return }
        erasing = true
        let scalars = Self.letters(text)
        func finish(_ gone: Bool) { erasing = false; host.voiceDidEdit(); done(gone) }
        func remove(_ left: Int, rounds: Int) {
            if left == 0 { finish(true); return }
            guard rounds < 40 else { finish(false); return }
            let letters = String(String.UnicodeScalarView(scalars.prefix(left))).count
            // In parts, so that the host always shows some of the phrase to check against.
            let count = min(letters, 40)
            host.voiceEdit { for _ in 0..<count { host.voiceEditor.deleteBackward() } }
            settle(nil, reads: 0) { before in
                let shown = Self.letters(before ?? "")
                // One delete takes at least a scalar and at most a letter.
                let least = String(String.UnicodeScalarView(scalars.prefix(left))).dropLast(count).unicodeScalars.count
                for rest in stride(from: left - count, through: least, by: -1) where rest > 0 {
                    let part = scalars.prefix(rest), size = min(rest, shown.count)
                    if size > 0, part.suffix(size).elementsEqual(shown.suffix(size)) { remove(rest, rounds: rounds + 1); return }
                }
                if least == 0 { finish(true) } else { finish(false) }
            }
        }
        func settle(_ last: String??, reads: Int, _ then: @escaping @MainActor (String?) -> Void) {
            _ = schedule.after(0.03) {
                guard host.voiceEditor.documentIdentifier == document, reads < 16 else { finish(false); return }
                let before = host.voiceEditor.contextBefore
                if let last, last == before { then(before) } else { settle(.some(before), reads: reads + 1, then) }
            }
        }
        remove(scalars.count, rounds: 0)
    }

    // MARK: The report

    private func dropWritten(seen: Bool) {
        if case .undo = bar { bar = .none }
        report(seen: seen)
    }

    /// One answer from each list, never text.
    private func report(seen: Bool = true) {
        guard let written else { return }
        self.written = nil
        if case .undo = bar { bar = .none }
        guard written.counted else { return }
        var (outcome, share) = Self.judge(written.all.map(\.text).joined(), left: written.phrases.map(\.text).joined(), deletes: written.deletes,
                                          before: seen ? host?.voiceEditor.contextBefore : nil)
        if outcome == .unknown, visible, let changed = written.changed { (outcome, share) = changed }
        app.send(.init(op: .report, id: written.id, report: .init(outcome: outcome, share: share, restored: written.restored))) { _ in }
    }

    /// `all` was inserted and `left` is what Undo left of it.
    static func judge(_ all: String, left: String, deletes: Int, before: String?) -> (VoiceLink.Outcome, VoiceLink.EditedShare) {
        if left.isEmpty { return (.undone, .over60) }
        func share(_ kept: Int) -> VoiceLink.EditedShare {
            let changed = 100 * (all.count - kept) / max(1, all.count)
            switch changed {
            case ..<1: return kept == all.count ? .zero : .upTo10
            case ..<11: return .upTo10
            case ..<31: return .upTo30
            case ..<61: return .upTo60
            default: return .over60
            }
        }
        guard let shown = before, !shown.isEmpty else { return (.unknown, .unknown) }
        let before = plain(shown), left = plain(left)
        // Typing after it is no change to it.
        if before.contains(left) || (deletes == 0 && endsIn(left, before)) { return left.count == all.count ? (.kept, .zero) : (.edited, share(left.count)) }
        if deletes >= left.count { return (.deleted, .over60) }
        if deletes > 0, let count = start(of: left, before) { return (.edited, share(count)) }
        return (.unknown, .unknown)
    }

    /// How many letters from the start of `text`, but not all, stand right before the cursor.
    private static func start(of text: String, _ before: String?) -> Int? {
        stride(from: text.count - 1, through: 1, by: -1).first { endsIn(String(text.prefix($0)), before) }
    }

    // MARK: The hint in English mode

    /// Once, for people who have dictated: iOS lets no keyboard start its own dictation.
    var hintWaits: @MainActor () -> Bool = { false }
    private func offerHint() {
        guard let host else { return }
        guard host.voiceLanguage == .english, isAvailable, host.voiceFieldFits, visible else {
            if case .hint = bar { bar = .none }
            return
        }
        guard bar == .none, defaults.bool(forKey: Self.dictatedKey), !defaults.bool(forKey: Self.hintShownKey), !hintWaits() else { return }
        defaults.set(true, forKey: Self.hintShownKey)
        bar = .hint(systemMicrophoneBelow ? Text.hintBelow : Text.hintApple)
    }
    func dismissHint() { if case .hint = bar { bar = .none } }
}
