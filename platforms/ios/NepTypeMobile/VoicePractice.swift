import AVFoundation
import UIKit

/// One spoken sentence on the practice page: the app records it, recognises it and shows the text.
/// Without the keyboard, Full Access or a voice session, and nothing of it is saved or counted.
@MainActor final class VoicePractice {
    enum Cause: String { case unknown = "failed", busy = "mic_busy", noSound = "no_sound", lowMemory = "low_memory" }
    enum State: Equatable {
        case start, gettingReady, listening, writing, success(String), quiet, microphoneOff, unavailable, failed(Cause)
        var isTrying: Bool { self == .gettingReady || self == .listening || self == .writing }
    }

    private(set) var state = State.start { didSet { if state != oldValue { onChange() } } }
    var onChange: () -> Void = {}
    /// 0 to 10
    var level: Int { gate.level }

    private let model: VoiceModel, capture: VoiceCapture, permission: MicrophonePermission, session: VoiceSessionModel
    private let gate = VoiceGate()
    private var feed: VoiceFeed?, library: VoiceSession?
    /// Answers and events of an earlier try are ignored.
    private var attempt = 0
    /// Library calls that have not returned, so the model has to stay for now.
    private var working = 0, leaving = false
    /// The sentence is over; it may be before the library's session is there.
    private var ended = false
    private var limit: VoiceTimer?, observers: [NSObjectProtocol] = []
    private var schedule: VoiceSchedule { model.schedule }

    init(model: VoiceModel, capture: VoiceCapture, permission: MicrophonePermission, session: VoiceSessionModel) {
        self.model = model; self.capture = capture; self.permission = permission; self.session = session
    }

    /// The page is shown. Asks nothing and loads nothing.
    func open() {
        if observers.isEmpty { watch() }
        leaving = false
        state = rest
    }
    private var rest: State { model.hasFailed ? .unavailable : permission.access == .denied ? .microphoneOff : .start }

    /// The page is left: the try stops and its text goes.
    func leave() {
        cancel()
        state = rest
        release()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
    }

    // MARK: The person

    func tap() {
        switch state {
        case .start, .quiet, .failed: begin()
        case .listening: finish()
        default: break
        }
    }
    func tryAgain() { if case .success = state { state = rest } }

    private func begin() {
        guard !model.isStuck, model.speaker != .session, !session.isDictating else { state = .failed(.unknown); return }
        attempt += 1
        let mine = attempt
        switch permission.access {
        case .denied: state = .microphoneOff
        case .allowed: load(mine)
        case .undecided:
            permission.request { [weak self] allowed in
                guard let self, self.attempt == mine else { return }
                if allowed { self.load(mine) } else { self.state = .microphoneOff }
            }
        }
    }

    private func load(_ mine: Int) {
        model.speaker = .practice
        leaving = false
        ended = false
        state = .gettingReady
        model.load(for: .practice) { [weak self] ready, _ in
            guard let self, self.attempt == mine else { return }
            guard ready else { self.stop(.unavailable); return }
            self.listen(mine)
        }
    }

    private func listen(_ mine: Int) {
        let feed = VoiceFeed(rate: 48000)
        feed.event = { [weak self, schedule] event in schedule.main { [weak self] in if let self, self.attempt == mine { self.heard(event) } } }
        self.feed = feed
        gate.open(feed)
        do {
            try capture.start(receive: { [gate] in gate.receive($0) }, changed: { [weak self] in
                guard let self, self.attempt == mine, self.state.isTrying else { return }
                do { try self.capture.restart() } catch { self.fail(.noSound) }
            })
        } catch { fail(error as? VoiceCaptureError == .busy ? .busy : .noSound); return }
        wait(mine) { [weak self] in self?.fail(.noSound) }
    }

    private func wait(_ mine: Int, _ late: @escaping @MainActor () -> Void) {
        limit?.cancel()
        limit = schedule.after(VoiceModel.limit) { [weak self] in if self?.attempt == mine { late() } }
    }

    // MARK: The sentence

    private func heard(_ event: VoiceFeed.Event) {
        switch event {
        case .firstAudio: connect()
        case .endOfSpeech, .limit: finish()
        case .silence: stop(.quiet)
        case .failed: fail(.unknown)
        }
    }

    /// The first sound is there: from now on it reaches the library.
    private func connect() {
        guard let feed else { return }
        let mine = attempt, library = model.library
        working += 1
        schedule.background { [weak self, schedule] in
            let session = feed.isCancelled ? nil : VoiceSession.start(library, rate: feed.nextRate)
            if let session { feed.open(session, last: false) }
            schedule.main { [weak self] in
                guard let self else { session?.close(); return }
                self.working -= 1
                guard self.attempt == mine else {
                    if let session { self.close(session, feed) } else { self.working += 1; self.freed() }
                    return
                }
                guard let session else { self.fail(.unknown); return }
                self.limit?.cancel()
                self.library = session
                self.state = .listening
                if self.ended { self.finish() }
            }
        }
    }

    private func finish() {
        ended = true
        closeMicrophone()
        guard let feed, let session = library else { return }
        library = nil
        self.feed = nil
        working += 1
        state = .writing
        let mine = attempt
        // The queue is held by the call that runs over; the next try fails until it is back.
        wait(mine) { [weak self] in
            self?.model.isStuck = true
            feed.cancel()
            self?.stop(.failed(.unknown))
        }
        schedule.background { [weak self, schedule] in
            let result = session.finish()
            session.close()
            feed.forget()
            schedule.main { [weak self] in
                guard let self else { return }
                self.freed()
                guard self.attempt == mine else { return }
                switch result {
                case .text(let text, _): self.stop(Self.shown(text).map(State.success) ?? .quiet)
                case .noSpeech, .cancelled: self.stop(.quiet)
                case .error: self.fail(.unknown)
                }
            }
        }
        closing = feed
    }
    /// The feed of the sentence being written, to cancel it.
    private var closing: VoiceFeed?

    /// As the keyboard would insert it in an empty field in Nepali + EN, with both word rules.
    static func shown(_ transcript: String) -> String? {
        let text: String
        switch VoiceText.convert(transcript, before: "", after: "", mode: .nepali, flags: 3) {
        case .insert(let converted, _): text = converted
        case .none: text = transcript
        }
        return text.allSatisfy(\.isWhitespace) ? nil : text
    }

    private func fail(_ cause: Cause) { stop(.failed(cause)) }

    /// Ends the try, whatever it is doing, and shows `next`.
    private func stop(_ next: State) {
        attempt += 1
        limit?.cancel()
        closeMicrophone()
        closing?.cancel()
        closing = nil
        if let feed {
            feed.cancel()
            if let library { close(library, feed) }
        }
        (feed, library) = (nil, nil)
        state = next
        free()
    }
    private func closeMicrophone() {
        gate.close()
        feed?.close()
        capture.stop()
    }
    private func close(_ session: VoiceSession, _ feed: VoiceFeed) {
        working += 1
        schedule.background { [weak self, schedule] in
            session.close()
            feed.forget()
            schedule.main { [weak self] in self?.freed() }
        }
    }
    private func free() { if working == 0, !state.isTrying, model.speaker == .practice { model.speaker = nil } }
    private func freed() {
        working -= 1
        model.isStuck = false
        free()
        if leaving { release() }
    }
    /// Unloads the model, unless a voice session uses it, once no call is in the library.
    private func release() {
        if working > 0 { leaving = true; return }
        leaving = false
        model.leave(.practice)
    }

    // MARK: What stops a try from outside

    /// A try in progress is dropped; a text that is shown stays.
    private func cancel() { if state.isTrying { stop(.start) } else { attempt += 1 } }

    private func watch() {
        func on(_ name: Notification.Name, _ work: @escaping @MainActor (Notification) -> Void) {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { note in MainActor.assumeIsolated { work(note) } })
        }
        on(UIApplication.didEnterBackgroundNotification) { [weak self] _ in self?.cancel(); self?.release() }
        on(UIApplication.protectedDataWillBecomeUnavailableNotification) { [weak self] _ in self?.cancel() }
        on(UIApplication.didBecomeActiveNotification) { [weak self] _ in
            // Perhaps back from Settings.
            if let self, self.state == .microphoneOff || self.state == .start { self.state = self.rest }
        }
        on(AVAudioSession.interruptionNotification) { [weak self] note in
            if note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue { self?.cancel() }
        }
        on(AVAudioSession.routeChangeNotification) { [weak self] note in
            let reason = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt).flatMap(AVAudioSession.RouteChangeReason.init)
            if reason == .newDeviceAvailable || reason == .oldDeviceUnavailable { self?.cancel() }
        }
        on(AVAudioSession.mediaServicesWereResetNotification) { [weak self] _ in if let self, self.state.isTrying { self.fail(.noSound) } }
        on(UIApplication.didReceiveMemoryWarningNotification) { [weak self] _ in
            guard let self, self.state.isTrying else { return }
            self.fail(.lowMemory)
            self.release()
        }
    }
}
