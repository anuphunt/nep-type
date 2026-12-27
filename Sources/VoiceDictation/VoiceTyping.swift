import Foundation

/// Time and threads, so the tests can run a dictation without waiting.
public protocol VoiceSchedule: AnyObject, Sendable {
    @MainActor func after(_ seconds: Double, _ work: @escaping @MainActor @Sendable () -> Void) -> VoiceTimer
    /// One serial queue for everything slow in the voice library.
    func background(_ work: @escaping @Sendable () -> Void)
    func main(_ work: @escaping @MainActor @Sendable () -> Void)
}
@MainActor public protocol VoiceTimer: AnyObject { func cancel() }

/// A finished phrase on its way into the document.
public struct VoicePhrase: Equatable, Sendable {
    public let transcript: String
    /// What the phrase before it was inserted as, for an app that does not show its text.
    public let previous: String?
    /// For the practice screen: Nepali + EN with no text around it.
    public let practice: Bool
}
public enum VoiceInsertion: Equatable, Sendable {
    /// `text` is what went in. `asHeard`: Tab can swap it for the words as heard.
    case inserted(text: String, asHeard: Bool)
    /// The field is gone or cannot be written to safely.
    case refused
}
public enum HeldItem { case key(VoiceKey), text(String) }

/// The field a dictation belongs to: an input controller and its client.
@MainActor public protocol VoiceHost: AnyObject {
    /// Finishes the word being typed as Return does, without a newline.
    func voiceFinishWord()
    func voiceInsert(_ phrase: VoicePhrase) -> VoiceInsertion
    /// Swaps the latest phrase and its as-heard form. False when it is no longer there to swap.
    func voiceSwapAsHeard() -> Bool
    /// Enters what was typed meanwhile, as if it was typed now.
    func voiceType(_ item: HeldItem)
}

/// What the floating panel shows.
public enum VoicePanelState: Equatable, Sendable {
    case hidden
    case listening(VoicePartial, speech: Bool)
    case writing(microphone: Bool)
    case notice(String)
}
@MainActor public protocol VoiceDisplay: AnyObject {
    /// `asHeard`: with the line that offers Tab.
    func show(_ state: VoicePanelState, asHeard: Bool, host: VoiceHost?)
    func announce(_ text: String)
}

/// The one dictation of this process. It runs from the microphone opening to it closing, with one
/// library session for each phrase.
@MainActor public final class VoiceTyping {
    static let cap = 300.0, finishLimit = 15.0, firstAudioLimit = 3.0, offerTime = 5.0, noticeTime = 4.0

    @MainActor private final class Dictation {
        let host: VoiceHost, feed: VoiceFeed
        let practice: (@MainActor (VoicePracticeWord) -> Void)?
        /// The phrase session that is open. Set and cleared on the main thread.
        var session: VoiceSession?
        var microphoneOn = true
        /// Turned off on purpose: what was captured is still written.
        var stopping = false
        /// The open session heard its pause, or was told to end.
        var finishNow = false
        /// Nothing more is transcribed after the phrase in progress.
        var lastPhrase = false
        var heardAudio = false, lostDevice = false
        var phrases = 0, previous: String?, notice: String?, held = HeldKeys()
        var timers: [String: VoiceTimer] = [:], said: VoicePracticeWord?

        init(host: VoiceHost, feed: VoiceFeed, practice: (@MainActor (VoicePracticeWord) -> Void)?) {
            (self.host, self.feed, self.practice) = (host, feed, practice)
        }
        func tell(_ word: VoicePracticeWord) { if said != word { said = word; practice?(word) } }
    }

    private let library: VoiceLibrary, capture: VoiceCapture, permission: MicrophonePermission, secureInput: SecureInput
    private let schedule: VoiceSchedule, display: VoiceDisplay
    private let installation: VoiceInstallation, switchedOn: @MainActor () -> Bool
    private var current: Dictation?
    /// The voice queue has work of a dictation, which may already have been given up.
    private var working = false
    private var loaded = false, typingHeld = false
    private var offerTimer: VoiceTimer?, noticeTimer: VoiceTimer?, notice: String?
    private weak var offerHost: VoiceHost?
    /// Code of the load that failed. Voice typing is not offered again until the process restarts.
    public private(set) var loadFailure: Int32?

    public init(library: VoiceLibrary, capture: VoiceCapture, permission: MicrophonePermission, secureInput: SecureInput,
                schedule: VoiceSchedule, display: VoiceDisplay, installation: VoiceInstallation, switchedOn: @escaping @MainActor () -> Bool) {
        (self.library, self.capture, self.permission, self.secureInput) = (library, capture, permission, secureInput)
        (self.schedule, self.display, self.installation, self.switchedOn) = (schedule, display, installation, switchedOn)
    }

    // MARK: What the controller asks

    public func availability(english: Bool) -> VoiceAvailability {
        installation.availability(loadFailed: loadFailure != nil, switchedOn: switchedOn(), english: english)
    }
    public var isDenied: Bool { permission.access == .denied }
    public var isActive: Bool { current != nil }
    /// The panel is this feature's, so the candidate row and the hints stay away.
    public func belongs(to host: VoiceHost) -> Bool { current?.host === host }

    /// Every key-down goes here first. True: the key was used and the app must not get it.
    public func key(_ key: VoiceKey, host: VoiceHost, english: Bool) -> Bool {
        if typingHeld { return false }
        guard let dictation = current else {
            clearNotice()
            if offerTimer != nil {
                if key.kind == .tab, offerHost === host, host.voiceSwapAsHeard() { return true }
                endOffer()
            }
            guard key.kind == .optionV, availability(english: english) == .offered else { return false }
            if !key.isRepeat { start(host: host) }
            return true
        }
        if dictation.host !== host { clientLost(canWrite: false); return self.key(key, host: host, english: english) }
        switch key.kind {
        case .optionV:
            if !key.isRepeat { stop() }
        case .escape:
            if !key.isRepeat { discard(notice: nil, word: .cancelled) }
        case .tab where offerTimer != nil && host.voiceSwapAsHeard(): break
        default:
            endOffer()
            if dictation.practice == nil { dictation.held.add(key) }
            stop()
        }
        return true
    }

    /// The menu item: the same as Option-V.
    public func toggle(host: VoiceHost, english: Bool) {
        if current != nil { stop(); return }
        endOffer()
        if availability(english: english) == .offered { start(host: host) }
    }

    /// Runs `change` now, or in its place among the typed characters once the last phrase is written.
    public func changeMode(_ change: @escaping @MainActor () -> Void) {
        guard let dictation = current, !typingHeld else { change(); return }
        dictation.held.add(mode: change)
        stop()
    }

    /// The field that started the dictation is going away, or can no longer be told from another.
    /// The phrase in progress is dropped. Typed characters go into that field, if it still takes them.
    public func clientLost(canWrite: Bool) {
        endOffer()
        guard current != nil else { return }
        discard(notice: VoiceWording.stopped, word: .cancelled, canWrite: canWrite)
    }

    /// `host` left its field, where Tab could still have swapped the last phrase.
    public func endOffer(of host: VoiceHost) { if offerHost === host { endOffer() } }
    /// A mode change waits for the phrase in progress.
    public var holdsMode: Bool { current?.held.hasMode == true }

    // MARK: Practice

    /// After the gate accepted the mark. English mode does not matter here.
    public func practise(host: VoiceHost, report: @escaping @MainActor (VoicePracticeWord) -> Void) {
        endOffer()
        guard current == nil, !working else { report(.failed); return }
        guard availability(english: false) == .offered else { report(.unavailable); return }
        start(host: host, practice: report)
    }
    public var isPractising: Bool { current?.practice != nil }
    public func stopPractice() { if isPractising { stop() } }
    public func endPractice() { if isPractising { discard(notice: nil, word: .cancelled) } }
    /// The answer to `check`.
    public var practiceState: VoicePracticeWord {
        if availability(english: false) != .offered { return .unavailable }
        switch permission.access {
        case .allowed: return .ready
        case .denied: return .denied
        case .undecided: return .ready
        }
    }

    // MARK: Start

    private func start(host: VoiceHost, practice: (@MainActor (VoicePracticeWord) -> Void)? = nil) {
        func refuse(_ notice: String, _ word: VoicePracticeWord) {
            if let practice { practice(word) } else { show(notice: notice, host: host) }
        }
        if working { refuse(VoiceWording.stillStopping, .failed); return }
        if secureInput.isOn { refuse(VoiceWording.secure, .secure); return }
        if practice == nil { host.voiceFinishWord() }
        switch permission.access {
        case .denied: refuse(VoiceWording.denied, .denied); return
        case .undecided:
            practice?(.asking)
            // The answer never opens the microphone: only a key or a click does.
            permission.request { [weak self, weak host] allowed in
                if let practice { practice(allowed ? .ready : .denied); return }
                if self?.current == nil { self?.show(notice: allowed ? VoiceWording.ready : VoiceWording.denied, host: host) }
            }
            return
        case .allowed: break
        }
        guard capture.hasDevice else { refuse(VoiceWording.noMicrophone, .noMicrophone); return }

        let feed = VoiceFeed(rate: capture.rate), schedule = schedule
        let dictation = Dictation(host: host, feed: feed, practice: practice)
        feed.event = { [weak self, weak dictation] event in
            schedule.main { if let dictation { self?.heard(event, dictation) } }
        }
        do {
            try capture.start(receive: { feed.receive($0) }, changed: { [weak self, weak dictation] in
                if let dictation { self?.configurationChanged(dictation) }
            })
        } catch {
            capture.stop()
            let word: VoicePracticeWord = switch error as? VoiceCaptureError {
            case .noDevice: .noMicrophone
            case .busy: .microphoneBusy
            case .noSound: .noSound
            default: .failed
            }
            refuse(word == .noMicrophone ? VoiceWording.noMicrophone : VoiceWording.microphoneFailed, word)
            return
        }
        clearNotice()
        current = dictation
        dictation.tell(.starting)
        if practice == nil { display.announce(VoiceWording.announceOn) }
        timer("cap", Self.cap, dictation) { $0.stop(notice: VoiceWording.offAfterFiveMinutes) }
        awaitAudio(dictation)
        watch(dictation)
        poll(dictation)
        openSession(dictation, last: false)
        refresh()
    }

    private func timer(_ name: String, _ seconds: Double, _ dictation: Dictation, _ work: @escaping @MainActor @Sendable (VoiceTyping) -> Void) {
        dictation.timers[name]?.cancel()
        dictation.timers[name] = schedule.after(seconds) { [weak self, weak dictation] in
            if let self, let dictation, self.current === dictation { work(self) }
        }
    }

    /// A microphone can be open and give nothing, also after it was opened again.
    private func awaitAudio(_ dictation: Dictation) {
        timer("audio", Self.firstAudioLimit, dictation) { voice in
            if voice.current?.heardAudio == true { voice.loseDevice() }
            else { voice.discard(notice: VoiceWording.microphoneFailed, word: .noSound) }
        }
    }

    /// Once a second: secure input, and the switch in Typing Settings.
    private func watch(_ dictation: Dictation) {
        timer("watch", 1, dictation) { voice in
            if voice.secureInput.isOn { voice.discard(notice: VoiceWording.secure, word: .secure); return }
            if !voice.switchedOn() { voice.stop() }
            if let dictation = voice.current { voice.watch(dictation) }
        }
    }
    /// Four times a second: the words so far, for the panel only.
    private func poll(_ dictation: Dictation) {
        timer("poll", 0.25, dictation) { voice in
            voice.refresh()
            if let dictation = voice.current { voice.poll(dictation) }
        }
    }

    // MARK: Events

    private func heard(_ event: VoiceFeed.Event, _ dictation: Dictation) {
        guard current === dictation else { return }
        switch event {
        case .firstAudio:
            dictation.timers.removeValue(forKey: "audio")?.cancel()
            if dictation.microphoneOn, !dictation.heardAudio { dictation.tell(.listening) }
            dictation.heardAudio = true
        case .endOfSpeech:
            dictation.finishNow = true
            // A practice is one phrase.
            if dictation.practice != nil { dictation.lastPhrase = true; closeMicrophone(dictation) }
        case .limit:
            dictation.finishNow = true
            dictation.lastPhrase = !dictation.stopping
            if dictation.practice != nil { closeMicrophone(dictation) }
        case .silence:
            // Turned off meanwhile: what is still held is written first.
            if dictation.stopping { dictation.finishNow = true } else { discard(notice: silenceNotice(dictation), word: .nothing); return }
        case .failed: discard(notice: VoiceWording.couldNotFinish, word: .failed); return
        }
        advance(dictation)
    }

    private func silenceNotice(_ dictation: Dictation) -> String { dictation.phrases == 0 ? VoiceWording.nothingHeard : VoiceWording.off }

    private func configurationChanged(_ dictation: Dictation) {
        guard current === dictation, dictation.microphoneOn else { return }
        guard capture.hasDevice, (try? capture.restart()) != nil else { loseDevice(); return }
        dictation.feed.awaitAudio()
        awaitAudio(dictation)
    }
    private func loseDevice() {
        current?.lostDevice = true
        stop()
    }

    /// Microphone off; everything captured so far is still written.
    private func stop(notice: String? = nil) {
        guard let dictation = current, !dictation.stopping else { return }
        dictation.stopping = true
        dictation.notice = notice
        closeMicrophone(dictation)
        // A model load that does not end is given up like a late result.
        if working, dictation.session == nil { waitForResult(dictation) }
        advance(dictation)
    }

    private func closeMicrophone(_ dictation: Dictation) {
        guard dictation.microphoneOn else { return }
        dictation.microphoneOn = false
        capture.stop()
        dictation.feed.close()
        for name in ["cap", "audio", "poll"] { dictation.timers.removeValue(forKey: name)?.cancel() }
        if dictation.practice == nil { display.announce(VoiceWording.announceOff) }
    }

    // MARK: Sessions, one after another on the voice queue

    /// The next step, whenever the voice queue is free.
    private func advance(_ dictation: Dictation) {
        guard current === dictation else { return }
        if !working {
            if dictation.session != nil {
                if dictation.finishNow || dictation.stopping { finishSession(dictation) }
            } else if dictation.stopping {
                if dictation.practice == nil, dictation.feed.hasHeld { openSession(dictation, last: true) }
                else { end(dictation, notice: dictation.notice); return }
            } else { openSession(dictation, last: false) }
        }
        refresh()
    }

    private func openSession(_ dictation: Dictation, last: Bool) {
        working = true
        dictation.finishNow = last
        if last { waitForResult(dictation) }
        let library = library, feed = dictation.feed, load = !loaded, schedule = schedule
        schedule.background { [weak self, weak dictation] in
            let code = load ? library.load() : 0
            var session: VoiceSession?
            if code == 0, !feed.isCancelled {
                session = VoiceSession.start(library, rate: feed.nextRate)
                if let session { feed.open(session, last: last) }
            }
            if feed.isCancelled { session?.close(); feed.forget(); session = nil }
            schedule.main { [session] in
                self?.working = false
                if code == 0 { self?.loaded = true } else { self?.loadFailure = code }
                guard let self, let dictation, self.current === dictation else { self?.closeOrphan(session, feed); return }
                if code != 0 { self.discard(notice: VoiceWording.reinstall, word: .unavailable); return }
                guard let session else { self.discard(notice: VoiceWording.couldNotFinish, word: .failed); return }
                dictation.session = session
                self.advance(dictation)
            }
        }
    }

    /// The dictation ended while its session was on the way to the main thread.
    private func closeOrphan(_ session: VoiceSession?, _ feed: VoiceFeed) {
        guard let session else { return }
        working = true
        let schedule = schedule
        schedule.background { [weak self] in
            session.cancel(); session.close(); feed.forget()
            schedule.main { self?.working = false }
        }
    }

    private func finishSession(_ dictation: Dictation) {
        guard let session = dictation.session else { return }
        working = true
        dictation.finishNow = false
        dictation.feed.pause()
        waitForResult(dictation)
        if !dictation.microphoneOn { dictation.tell(.writing) }
        let feed = dictation.feed, schedule = schedule
        schedule.background { [weak self, weak dictation] in
            let result = session.finish()
            session.close()
            feed.forget()
            schedule.main {
                self?.working = false
                guard let self, let dictation, self.current === dictation else { return }
                dictation.session = nil
                self.finished(result, dictation)
            }
        }
    }

    private func waitForResult(_ dictation: Dictation) {
        timer("result", Self.finishLimit, dictation) { $0.discard(notice: VoiceWording.couldNotFinish, word: .failed) }
    }

    private func finished(_ result: VoiceResult, _ dictation: Dictation) {
        dictation.timers.removeValue(forKey: "result")?.cancel()
        // The person asked to stop, and there is more they said.
        let more = dictation.stopping && dictation.practice == nil && dictation.feed.hasHeld
        switch result {
        case .text(let text, let limit):
            if secureInput.isOn { discard(notice: VoiceWording.secure, word: .secure); return }
            let phrase = VoicePhrase(transcript: text, previous: dictation.previous, practice: dictation.practice != nil)
            guard case .inserted(let inserted, let asHeard) = dictation.host.voiceInsert(phrase) else {
                discard(notice: VoiceWording.stopped, word: .cancelled)
                return
            }
            dictation.phrases += 1
            dictation.previous = inserted
            offer(asHeard && dictation.practice == nil && dictation.held.isEmpty, host: dictation.host)
            dictation.tell(.text)
            if dictation.practice != nil { end(dictation, notice: nil); return }
            if (limit || dictation.lastPhrase), !more {
                dictation.feed.dropHeld()
                end(dictation, notice: dictation.notice ?? VoiceWording.off)
                return
            }
        case .noSpeech:
            if !more {
                dictation.tell(dictation.lostDevice ? .microphoneLost : .nothing)
                end(dictation, notice: dictation.notice ?? silenceNotice(dictation))
                return
            }
        case .cancelled, .error:
            discard(notice: VoiceWording.couldNotFinish, word: .failed)
            return
        }
        advance(dictation)
    }

    // MARK: End

    /// Ends at once. The phrase in progress is dropped, what was typed is not.
    private func discard(notice: String?, word: VoicePracticeWord, canWrite: Bool = true) {
        guard let dictation = current else { return }
        // First the microphone, then the library: cancel gets through while finish waits.
        closeMicrophone(dictation)
        dictation.feed.cancel()
        if let session = dictation.session, !working { closeOrphan(session, dictation.feed) }
        dictation.tell(word)
        end(dictation, notice: notice, canWrite: canWrite)
    }

    private func end(_ dictation: Dictation, notice: String?, canWrite: Bool = true) {
        closeMicrophone(dictation)
        dictation.feed.cancel()
        dictation.timers.values.forEach { $0.cancel() }
        current = nil
        let items = canWrite ? dictation.held.items : []
        if !items.isEmpty { endOffer() }
        typingHeld = true
        for item in items {
            switch item {
            case .text(let text, let event):
                dictation.host.voiceType(event.map { .key(VoiceKey(.text(text), event: $0)) } ?? .text(text))
            case .mode(let change): change()
            }
        }
        if !canWrite { dictation.held.items.forEach { if case .mode(let change) = $0 { change() } } }
        typingHeld = false
        guard dictation.practice == nil else { return }
        let lines = [notice, dictation.held.skipped ? VoiceWording.keysNotApplied : nil].compactMap { $0 }
        if lines.isEmpty { refresh() } else { show(notice: lines.joined(separator: "\n"), host: dictation.host) }
    }

    // MARK: Panel

    private func offer(_ on: Bool, host: VoiceHost) {
        offerTimer?.cancel()
        offerTimer = nil
        offerHost = on ? host : nil
        if on { offerTimer = schedule.after(Self.offerTime) { [weak self] in self?.endOffer() } }
    }
    private func endOffer() {
        guard offerTimer != nil, let host = offerHost else { offerTimer?.cancel(); offerTimer = nil; return }
        offer(false, host: host)
        refresh()
    }

    private func show(notice: String, host: VoiceHost?) {
        noticeTimer?.cancel()
        noticeTimer = schedule.after(Self.noticeTime) { [weak self] in self?.clearNotice() }
        self.notice = notice
        display.show(.notice(notice), asHeard: offerTimer != nil, host: host)
    }
    private func clearNotice() {
        guard noticeTimer != nil else { return }
        noticeTimer?.cancel()
        (noticeTimer, notice) = (nil, nil)
        refresh()
    }

    private func refresh() {
        guard let dictation = current else {
            display.show(notice.map { .notice($0) } ?? .hidden, asHeard: offerTimer != nil, host: offerHost)
            return
        }
        if dictation.practice != nil {
            if dictation.microphoneOn, dictation.feed.isSpeech { dictation.tell(.hearing) }
            if !dictation.microphoneOn { dictation.tell(.writing) }
            return
        }
        let state: VoicePanelState = if !dictation.microphoneOn { .writing(microphone: false) }
            else if working, dictation.session != nil { .writing(microphone: true) }
            else { .listening(dictation.feed.partial ?? VoicePartial(), speech: dictation.feed.isSpeech) }
        display.show(state, asHeard: offerTimer != nil, host: dictation.host)
    }
}
