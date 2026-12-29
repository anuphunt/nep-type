import AVFoundation
import UIKit

/// What the session needs from iOS, so that the tests can stand in for it.
@MainActor protocol VoiceSurroundings: AnyObject {
    /// The door through which the keyboard asks.
    func openPort(_ answer: @escaping @MainActor (VoiceLink.Request) -> VoiceLink.Reply) -> Bool
    func closePort()
    /// Asks iOS to let the app run on for a while without sound.
    func keepRunning(_ expired: @escaping @MainActor () -> Void)
    func stopRunning()
    /// Only in front. Showing it again changes nothing.
    func showActivity(_ on: Bool)
    func hint()
    var countsUse: Bool { get }
    func count(_ fields: [String: String])
}

/// A voice session: the microphone is open and the model is loaded, for a time the person can see
/// and end. Inside it, one dictation at a time, each with one library session after another.
@MainActor final class VoiceSessionModel: ObservableObject {
    enum State: Equatable {
        case off, starting, on
        /// The microphone was never asked for.
        case needsPermission
        /// The keyboard was never seen with Full Access, which it needs to reach the app.
        case needsAccess
        case refused, failed
    }
    enum End { case person, interrupted, idle, error, cap, memory }

    static let cap = 300.0, heartbeat = 3.0, holdTime = 300.0, portTime = 30.0, reportTime = 70.0, tickTime = 0.25
    static let lengths = [5, 15, 60]
    private static let lengthKey = "neptype.voice.minutes"

    @Published private(set) var state = State.off
    /// The keyboard opened the app for this session, so the person has somewhere to go back to.
    @Published private(set) var fromKeyboard = false

    private final class Dictation {
        let id: String, feed: VoiceFeed, startedAt: Double
        var session: VoiceSession?
        /// The open phrase is to be finished; what the feed holds is one last phrase; nothing more is captured.
        var finishNow = false, last = false, stopping = false
        var done = false, cancelled = false
        var lastAsked: Double, phrases: [VoiceLink.Phrase] = [], count = 0
        var stop: VoiceLink.Stop?
        /// When `finish` was called.
        var finishing: Double?
        var tally = VoiceTally()
        init(id: String, feed: VoiceFeed, now: Double) { self.id = id; self.feed = feed; startedAt = now; lastAsked = now }
    }

    let model: VoiceModel
    private let capture: VoiceCapture, permission: MicrophonePermission, surroundings: VoiceSurroundings, defaults: UserDefaults
    private let gate = VoiceGate()
    private var current: Dictation?
    /// A call for a phrase is on its way in the library, or a phrase that was cancelled is being closed.
    private var working = false
    /// The model goes when that call has returned.
    private var leaving = false
    private var failure: VoiceLink.Failure?, code: Int32?
    private var idleSince = 0.0, stoppedAt = 0.0, endedAt: Double?, lastRequest = 0.0
    private var loadSeconds: Double?
    private var ticking = false, watching = false, starts = 0
    /// Dictations that are over but may still get a report.
    private var counting: [(id: String, due: Double, tally: VoiceTally)] = []

    private var schedule: VoiceSchedule { model.schedule }
    private var now: Double { model.clock() }
    var shared: VoiceShared { model.shared }

    init(model: VoiceModel, capture: VoiceCapture, permission: MicrophonePermission, surroundings: VoiceSurroundings, defaults: UserDefaults = .standard) {
        self.model = model; self.capture = capture; self.permission = permission; self.surroundings = surroundings; self.defaults = defaults
    }

    var isOn: Bool { state == .on || state == .starting }
    var isDictating: Bool { current.map { !$0.done } ?? false }
    /// Without a dictation the microphone closes after this many minutes.
    var minutes: Int {
        get { let value = defaults.integer(forKey: Self.lengthKey); return Self.lengths.contains(value) ? value : 60 }
        set { objectWillChange.send(); defaults.set(newValue, forKey: Self.lengthKey) }
    }

    /// Set by the app. Without a passcode iOS does not tell an app that the device locks.
    var hasPasscode: @MainActor () -> Bool = { true }
    @Published private(set) var noPasscode = false
    private var passcodeSeen = 0.0
    /// What counts without a passcode, whatever was chosen, so that a lock nobody told of ends the session soon.
    static let unlockedMinutes = 5
    func lookForPasscode() {
        passcodeSeen = now
        let missing = !hasPasscode()
        if missing != noPasscode { noPasscode = missing }
    }

    // MARK: Start

    /// The app was opened by `neptype://voice`. Any app can do that, so only the keyboard's fresh stamp starts something.
    func openedByAddress() {
        guard shared.takeStamp(), shared.isOn else { return }
        fromKeyboard = true
        start()
    }

    func start() {
        guard !isOn, shared.isOn else { return }
        // Open before anything can fail, so that the keyboard can be told why.
        guard surroundings.openPort({ [weak self] in self?.answer($0) ?? .init(accepted: false) }) else { fail(.unsupported); return }
        (failure, code) = (nil, nil)
        guard model.isSupported else { fail(.unsupported); return }
        guard !model.isStuck else { fail(.busy); return }
        switch permission.access {
        case .allowed:
            // A keyboard that opened the app has it.
            if !fromKeyboard, !accessSkipped, !accessSeen() { state = .needsAccess; failure = .steps; closeLater() } else { open() }
        case .denied: state = .refused; failure = .microphone; closeLater()
        case .undecided: state = .needsPermission; failure = .steps; closeLater()
        }
    }

    /// "Continue" under the explanation.
    func askPermission() {
        guard state == .needsPermission else { return }
        permission.request { [weak self] _ in self?.state = .off; self?.start() }
    }

    /// Set by the app: whether the keyboard has been seen with Full Access.
    var accessSeen: @MainActor () -> Bool = { true }
    private var accessSkipped = false
    /// On without Full Access: it may be on already, which only the keyboard can see.
    func skipAccess() {
        guard state == .needsAccess else { return }
        accessSkipped = true
        state = .off
        start()
    }

    /// The app is in front again, perhaps back from Settings.
    func becameActive() {
        // iOS refuses it while a cold start is not in front yet.
        if isOn { surroundings.showActivity(true) }
        lookForPasscode()
        if state == .refused, permission.access == .allowed { state = .off; start() }
    }

    private func open() {
        stopClosing()
        watch()
        lookForPasscode()
        do {
            try capture.start(receive: { [gate] in gate.receive($0) }, changed: { [weak self] in
                guard let self, self.isOn else { return }
                do { try self.capture.restart() } catch { self.end(.interrupted) }
            })
        } catch {
            capture.stop()
            fail(.library)
            return
        }
        state = .starting
        // Now, while the app is in front: the person may be back in the other app before the load ends.
        surroundings.showActivity(true)
        leaving = false
        starts += 1
        let mine = starts
        tick()
        model.load(for: .session) { [weak self] ready, seconds in
            guard let self, self.state == .starting, self.starts == mine else { return }
            guard ready else { self.capture.stop(); self.surroundings.showActivity(false); self.fail(.load); return }
            self.loadSeconds = seconds
            self.state = .on
            self.idleSince = self.now
            self.surroundings.hint()
        }
    }

    private func fail(_ why: VoiceLink.Failure) {
        failure = why
        state = .failed
        closeLater()
        surroundings.hint()
    }

    // MARK: What the keyboard asks

    func answer(_ request: VoiceLink.Request) -> VoiceLink.Reply {
        lastRequest = now
        let known = request.id != nil && request.id == current?.id
        if known { current?.lastAsked = now }
        var accepted = known, refusal: VoiceLink.Failure?
        switch request.op {
        case .status: accepted = true
        case .start: (accepted, refusal) = begin(request)
        case .stop: if known { stop(request.changed == true ? .changed : .person) }
        case .cancel: if known { cancel(request.changed == true ? .changed : .person) }
        case .take: break
        case .ack: if known, let number = request.number { forget(upTo: number, inserted: request.inserted == true) }
        case .report: accepted = report(request)
        case .end: accepted = true; end(.person)
        }
        var reply = VoiceLink.Reply(accepted: accepted, session: state == .on, starting: state == .starting, failure: refusal ?? (failure == .busy && !model.isStuck ? nil : failure),
                                    code: code, counted: surroundings.countsUse)
        guard let dictation = current else { return reply }
        reply.id = dictation.id
        reply.phase = dictation.done ? .stopped : dictation.stopping ? .finishing : .listening
        reply.writing = dictation.finishing != nil
        reply.speech = dictation.feed.isSpeech
        reply.level = gate.level
        if dictation.session != nil, !working { reply.partial = dictation.feed.partial.map { $0.committed + $0.pending } ?? "" }
        reply.waiting = dictation.phrases.count
        reply.stop = dictation.stop
        if request.op == .take, known { reply.phrase = dictation.phrases.first { $0.number > request.number ?? 0 } }
        return reply
    }

    private func begin(_ request: VoiceLink.Request) -> (Bool, VoiceLink.Failure?) {
        guard let id = request.id else { return (false, nil) }
        if let current, current.id == id { return (!current.done, nil) }
        if model.isStuck { return (false, .busy) }
        guard state == .on else { return (false, nil) }
        if isDictating || model.speaker == .practice { return (false, .busy) }
        // Text of an earlier dictation that nobody took gives way.
        if let current { settle(current) }
        let feed = VoiceFeed(rate: capture.rate), dictation = Dictation(id: id, feed: feed, now: now)
        dictation.tally.mode = request.mode ?? .mixed
        dictation.tally.rules = request.rules ?? .none
        (dictation.tally.load, loadSeconds) = (loadSeconds, nil)
        feed.event = { [weak self, weak dictation, schedule] event in
            schedule.main { [weak self, weak dictation] in if let dictation { self?.heard(event, dictation) } }
        }
        current = dictation
        model.speaker = .session
        gate.open(feed)
        advance(dictation)
        return (true, nil)
    }

    private func forget(upTo number: Int, inserted: Bool) {
        guard let dictation = current else { return }
        if inserted { for phrase in dictation.phrases where phrase.number <= number { dictation.tally.inserted(phrase.text) } }
        dictation.phrases.removeAll { $0.number <= number }
        if dictation.done, dictation.phrases.isEmpty { settle(dictation) }
    }

    // MARK: One dictation

    private func heard(_ event: VoiceFeed.Event, _ dictation: Dictation) {
        guard current === dictation, !dictation.done else { return }
        switch event {
        case .firstAudio: return
        case .endOfSpeech: dictation.finishNow = true
        case .limit:
            dictation.finishNow = true
            dictation.last = true
            stop(.limit)
            return
        case .silence:
            guard dictation.stopping else { discard(.silence); return }
            dictation.finishNow = true
        case .failed(let code): broke(code); return
        }
        advance(dictation)
    }

    /// Listening stops; what was captured is still written.
    private func stop(_ why: VoiceLink.Stop) {
        guard let dictation = current, !dictation.stopping, !dictation.done else { return }
        dictation.stopping = true
        dictation.stop = why
        gate.close()
        dictation.feed.close()
        advance(dictation)
    }

    /// Everything that is not in the document yet goes away.
    private func cancel(_ why: VoiceLink.Stop) {
        guard let dictation = current else { return }
        dictation.phrases = []
        discard(why)
        settle(dictation)
        current = nil
    }

    private func discard(_ why: VoiceLink.Stop) {
        guard let dictation = current, !dictation.done else { return }
        gate.close()
        dictation.cancelled = true
        dictation.feed.cancel()
        if let session = dictation.session, !working { close(session, dictation.feed) }
        dictation.session = nil
        complete(dictation, why)
    }

    private func close(_ session: VoiceSession, _ feed: VoiceFeed) {
        working = true
        schedule.background { [weak self, schedule] in
            session.close()
            feed.forget()
            schedule.main { [weak self] in self?.freed() }
        }
    }

    private func complete(_ dictation: Dictation, _ why: VoiceLink.Stop) {
        gate.close()
        dictation.stop = dictation.stop ?? why
        dictation.done = true
        dictation.finishing = nil
        (idleSince, stoppedAt) = (now, now)
        if model.speaker == .session, !working { model.speaker = nil }
        if dictation.phrases.isEmpty { settle(dictation) }
    }

    /// The library failed: no text for this phrase, and the session ends.
    private func broke(_ code: Int32) {
        self.code = code
        current?.tally.code = code
        current?.stop = .error
        discard(.error)
        end(.error)
    }

    /// The library is free again. A dictation that started meanwhile has its sound waiting.
    private func freed() {
        working = false
        model.isStuck = false
        if leaving { leaving = false; model.leave(.session) }
        if let current, !current.done { advance(current) } else if model.speaker == .session { model.speaker = nil }
    }

    private func advance(_ dictation: Dictation) {
        guard current === dictation, !dictation.done, !working else { return }
        if dictation.session != nil {
            if dictation.finishNow || dictation.stopping { finish(dictation) }
        } else if !dictation.stopping {
            open(dictation, last: false)
        } else if dictation.feed.hasHeld, !dictation.last {
            open(dictation, last: true)
        } else {
            complete(dictation, .person)
        }
    }

    private func open(_ dictation: Dictation, last: Bool) {
        working = true
        dictation.finishNow = last
        dictation.last = last
        let feed = dictation.feed, library = model.library, lastErrorCode = lastErrorCode
        schedule.background { [weak self, schedule] in
            let session = feed.isCancelled ? nil : VoiceSession.start(library, rate: feed.nextRate)
            // The library keeps it for each thread.
            let code = session == nil ? lastErrorCode() : 0
            if let session { feed.open(session, last: last) }
            schedule.main { [weak self] in
                guard let self else { return }
                self.working = false
                guard self.current === dictation, !dictation.done else {
                    // Cancelled on the way here.
                    if let session { self.close(session, feed) } else { self.freed() }
                    return
                }
                guard let session else { self.broke(code); return }
                dictation.session = session
                self.advance(dictation)
            }
        }
    }
    /// Set where the real library is; a fake has no error number.
    var lastErrorCode: @Sendable () -> Int32 = { 0 }

    private func finish(_ dictation: Dictation) {
        guard let session = dictation.session else { return }
        working = true
        dictation.finishNow = false
        dictation.feed.pause()
        dictation.finishing = now
        let feed = dictation.feed
        schedule.background { [weak self, schedule] in
            let json = session.finishJSON()
            session.close()
            feed.forget()
            schedule.main { [weak self] in
                guard let self else { return }
                guard self.current === dictation, !dictation.done else { self.freed(); return }
                self.working = false
                dictation.tally.wait = max(dictation.tally.wait ?? 0, self.now - (dictation.finishing ?? self.now))
                dictation.session = nil
                dictation.finishing = nil
                self.finished(json, dictation)
            }
        }
    }

    private func finished(_ json: String?, _ dictation: Dictation) {
        dictation.tally.speech += VoiceResult.speechSeconds(json)
        switch VoiceResult(json: json) {
        case .text(let text, let limit):
            dictation.count += 1
            dictation.phrases.append(.init(number: dictation.count, text: text))
            if limit { complete(dictation, .limit); return }
        case .noSpeech:
            // After Done, sound captured during the last recognition can still hold words.
            if !(dictation.stopping && dictation.feed.hasHeld && !dictation.last) { complete(dictation, .noSpeech); return }
        case .cancelled: complete(dictation, .person); return
        case .error(let code): broke(code); return
        }
        advance(dictation)
    }

    // MARK: Counting

    /// No more text of this dictation can go into a document. The event waits for the keyboard's report.
    private func settle(_ dictation: Dictation) {
        guard !counted.contains(dictation.id) else { return }
        counted = (counted + [dictation.id]).suffix(8)
        guard surroundings.countsUse else { return }
        dictation.tally.stop = dictation.stop ?? .person
        if dictation.tally.phrases == 0 || endedAt != nil { send(dictation.tally); return }
        counting.append((dictation.id, now + Self.reportTime, dictation.tally))
        tick()
    }
    private var counted: [String] = []

    private func report(_ request: VoiceLink.Request) -> Bool {
        // A phrase still waits; a later report replaces this one.
        if let current, current.id == request.id, !counted.contains(current.id) { current.tally.report = request.report; return true }
        guard let index = counting.firstIndex(where: { $0.id == request.id }), let report = request.report else { return false }
        var tally = counting.remove(at: index).tally
        tally.report = report
        send(tally)
        return true
    }

    private func send(_ tally: VoiceTally) {
        guard surroundings.countsUse else { return }
        surroundings.count(tally.fields(model: model.identifier, version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"))
    }
    private func sendAll() {
        for item in counting { send(item.tally) }
        counting = []
    }

    // MARK: Time

    /// Runs while there is anything to watch.
    private func tick() {
        guard !ticking else { return }
        ticking = true
        _ = schedule.after(Self.tickTime) { [weak self] in
            guard let self else { return }
            self.ticking = false
            self.check()
            if self.isOn || self.endedAt != nil || !self.counting.isEmpty || self.current != nil { self.tick() }
        }
    }

    private func check() {
        let time = now
        if let dictation = current, !dictation.done {
            if let began = dictation.finishing, time - began > VoiceModel.limit {
                model.isStuck = true
                broke(0)
            } else if !dictation.stopping {
                if time - dictation.startedAt >= Self.cap { stop(.cap); end(.cap) }
                else if time - dictation.lastAsked > Self.heartbeat { stop(.changed) }
            }
        } else if let dictation = current, time - stoppedAt >= Self.holdTime {
            dictation.phrases = []
            settle(dictation)
            current = nil
        }
        for item in counting where item.due <= time { send(item.tally) }
        counting.removeAll { $0.due <= time }
        if state == .on, time - passcodeSeen >= 60 { lookForPasscode() }
        if state == .on, !isDictating, time - idleSince >= Double(noPasscode ? Self.unlockedMinutes : minutes) * 60 { end(.idle) }
        if let endedAt {
            // Nothing is left for the keyboard, and it has had time to hear why.
            let quiet = failure == nil && !model.isStuck && !isDictating && current?.phrases.isEmpty ?? true && time - max(endedAt, lastRequest) > 3
            if quiet || time - endedAt >= Self.portTime { shutDown() }
        }
    }

    // MARK: End

    /// The microphone closes now. A dictation in progress is still turned into text, and the
    /// keyboard can take it for as long as iOS lets the app run.
    func end(_ why: End) {
        guard isOn else { return }
        starts += 1
        switch why {
        case .person, .idle, .memory: stop(.person)
        case .interrupted: stop(.interrupted)
        case .cap: stop(.cap)
        case .error: stop(.error)
        }
        capture.stop()
        state = .off
        fromKeyboard = false
        surroundings.showActivity(false)
        surroundings.hint()
        closeLater()
        sendAll()
    }

    func switchChanged() { if !shared.isOn { end(.person); if !isOn { state = .off } } }

    private func closeLater() {
        endedAt = now
        surroundings.keepRunning { [weak self] in self?.shutDown() }
        tick()
    }
    private func stopClosing() {
        guard endedAt != nil else { return }
        endedAt = nil
        surroundings.stopRunning()
    }

    private func shutDown() {
        guard endedAt != nil else { return }
        if let dictation = current {
            dictation.phrases = []
            discard(.interrupted)
            settle(dictation)
        }
        current = nil
        sendAll()
        surroundings.closePort()
        // The library must not lose the model while a call is in it.
        if working { leaving = true } else { model.leave(.session) }
        stopClosing()
        (failure, code) = (nil, nil)
    }

    // MARK: What ends a session from outside

    private func watch() {
        guard !watching else { return }
        watching = true
        func on(_ name: Notification.Name, _ work: @escaping @MainActor (Notification) -> Void) {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { note in MainActor.assumeIsolated { work(note) } }
        }
        // A call, Siri, an alarm or another app that takes the microphone.
        on(AVAudioSession.interruptionNotification) { [weak self] note in
            if note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue { self?.end(.interrupted) }
        }
        on(AVAudioSession.routeChangeNotification) { [weak self] note in
            let reason = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt).flatMap(AVAudioSession.RouteChangeReason.init)
            if reason == .newDeviceAvailable || reason == .oldDeviceUnavailable { self?.end(.interrupted) }
        }
        on(AVAudioSession.mediaServicesWereResetNotification) { [weak self] _ in self?.end(.interrupted) }
        // The device locks. iOS sends this only where a passcode is set; `noPasscode` covers the rest.
        on(UIApplication.protectedDataWillBecomeUnavailableNotification) { [weak self] _ in self?.end(.interrupted) }
        // During a dictation iOS decides.
        on(UIApplication.didReceiveMemoryWarningNotification) { [weak self] _ in
            if let self, self.state == .on, !self.isDictating { self.end(.memory) }
        }
    }
}

extension VoiceResult {
    static func speechSeconds(_ json: String?) -> Double {
        let value = json.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
        return ((value?["speech_ms"] as? NSNumber)?.doubleValue ?? 0) / 1000
    }
}

/// The microphone runs through the whole session. Outside a dictation its sound is dropped here.
final class VoiceGate: @unchecked Sendable {
    private let lock = NSLock()
    private var feed: VoiceFeed?, loudness: Float = 0

    func open(_ feed: VoiceFeed) { lock.withLock { (self.feed, loudness) = (feed, 0) } }
    /// No sound reaches the feed after this returns.
    func close() { lock.withLock { (feed, loudness) = (nil, 0) } }
    /// 0 to 10
    var level: Int { lock.withLock { Int(min(10, loudness * 60)) } }

    func receive(_ chunk: VoiceChunk) {
        lock.withLock {
            guard let feed else { return }
            let energy = chunk.samples.reduce(Float(0)) { $0 + $1 * $1 } / Float(max(1, chunk.samples.count))
            loudness = max(energy.squareRoot(), loudness * 0.6)
            feed.receive(chunk)
        }
    }
}
