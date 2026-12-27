import Foundation

/// What the practice screen works on: its text box, the input source and the messages.
@MainActor public protocol VoicePracticeStage: AnyObject {
    /// The box takes the keyboard focus and is empty. It accepts one insert.
    func openBox()
    /// Puts the start mark in the box, unseen, or empties it again.
    func setMark(_ mark: String?)
    /// The box is empty and takes nothing.
    func closeBox()
    var keyboardIsSelected: Bool { get }
    func selectKeyboard()
    /// Selects the input source the person had before.
    func restoreKeyboard()
    func send(_ request: VoicePracticeRequest, number: UInt64)
    func show(_ state: VoicePracticeScreen.State)
}

/// The practice screen without its drawing. It decides nothing about the dictation: it shows what
/// the input method reports, and gives up when no answer comes.
@MainActor public final class VoicePracticeScreen {
    public enum Cause: String, CaseIterable, Sendable {
        case unknown = "failed", noMicrophone = "no_mic", microphoneLost = "mic_lost", microphoneBusy = "mic_busy"
        case noSound = "no_sound", lowMemory = "low_memory", secure, keyboard
    }
    public enum State: Equatable, Sendable {
        case start, preparing, listening(speech: Bool), writing, success(String), quiet, microphoneOff, unavailable, failed(Cause)
    }
    static let answerLimit = 5.0, repeatTime = 0.25, keyboardLimit = 3.0, insertLimit = 2.0, resultLimit = 20.0

    private enum Step {
        case idle
        /// Until macOS has switched to the keyboard.
        case switching
        /// Until the input method has read the mark.
        case waiting
        case running
    }
    public private(set) var state = State.start
    private weak var stage: VoicePracticeStage?
    private let schedule: VoiceSchedule
    private var step = Step.idle, mark = VoicePracticeMark(), asking = false, inserted: String?, heardText = false
    private var changedKeyboard = false, checking: UInt64?
    private var limit: VoiceTimer?, again: VoiceTimer?

    public init(stage: VoicePracticeStage, schedule: VoiceSchedule) { (self.stage, self.schedule) = (stage, schedule) }
    public var isTrying: Bool { step != .idle }

    // MARK: The person

    /// The microphone button, Option-V and Try again.
    public func click() {
        switch state {
        case .start, .quiet, .failed, .success: begin()
        case .listening: stop()
        case .preparing, .writing, .microphoneOff, .unavailable: break
        }
    }
    /// Any other key during a try stops it. The key itself is dropped.
    public func otherKey() {
        if case .listening = state { stop() } else if state == .preparing, step == .running, !asking { stop() }
    }
    public func escape() { if isTrying { leave(); show(.start) } }
    /// Another window or app is in front. The macOS prompt for the microphone does that too.
    public func lostFocus() { if isTrying, !asking { leave(); show(.start) } }
    public func close() {
        if isTrying { leave() }
        endCheck()
        stage?.closeBox()
        if changedKeyboard { changedKeyboard = false; stage?.restoreKeyboard() }
    }
    /// The person may have allowed the microphone in System Settings. macOS may have ended the
    /// input method for that, so the question is repeated.
    public func becameActive() {
        guard state == .microphoneOff, checking == nil else { return }
        let number = UInt64.random(in: 1...UInt64.max)
        checking = number
        limit = schedule.after(Self.answerLimit) { [weak self] in self?.endCheck(); self?.show(.start) }
        repeating { $0.stage?.send(.check, number: number) }
    }

    // MARK: One try

    private func begin() {
        guard let stage else { return }
        endCheck()
        (mark, inserted, heardText, asking) = (VoicePracticeMark(), nil, false, false)
        // First: the box keeps the keyboard focus only during a try.
        step = .switching
        stage.openBox()
        show(.preparing)
        if stage.keyboardIsSelected { ask(); return }
        changedKeyboard = true
        stage.selectKeyboard()
        limit = schedule.after(Self.keyboardLimit) { [weak self] in self?.fail(.keyboard) }
        repeating { if $0.stage?.keyboardIsSelected == true { $0.ask() } }
    }

    /// Repeated until the first answer: the input method may still be starting.
    private func ask() {
        step = .waiting
        stage?.setMark(mark.text)
        limit?.cancel()
        limit = schedule.after(Self.answerLimit) { [weak self] in self?.fail(.unknown) }
        repeating { $0.stage?.send(.start, number: $0.mark.number) }
    }

    private func repeating(_ work: @escaping @MainActor @Sendable (VoicePracticeScreen) -> Void) {
        again?.cancel()
        again = schedule.after(Self.repeatTime) { [weak self] in self?.repeating(work) }
        work(self)
    }

    private func stop() {
        guard step == .running else { return }
        stage?.send(.stop, number: mark.number)
        wait(Self.resultLimit)
    }
    /// The input method answers by itself in less; this is for one that has gone.
    private func wait(_ seconds: Double) {
        limit?.cancel()
        limit = schedule.after(seconds) { [weak self] in self?.fail(.unknown) }
    }

    public func received(_ message: VoicePracticeMessage<VoicePracticeWord>) {
        if let checking {
            guard message.number == checking else { return }
            endCheck()
            switch message.word {
            case .denied: break
            case .unavailable: show(.unavailable)
            default: show(.start)
            }
            return
        }
        guard step == .waiting || step == .running, message.number == mark.number else { return }
        if step == .waiting {
            step = .running
            again?.cancel()
            limit?.cancel()
            stage?.setMark(nil)
        }
        asking = message.word == .asking
        switch message.word {
        case .asking, .starting: show(.preparing)
        case .listening: show(.listening(speech: false))
        case .hearing: show(.listening(speech: true))
        case .writing: show(.writing); if inserted == nil { wait(Self.resultLimit) }
        case .text: heardText = true; finish()
        case .ready, .cancelled: end(.start)
        case .nothing: end(.quiet)
        case .denied: end(.microphoneOff)
        case .unavailable: end(.unavailable)
        case .failed, .noMicrophone, .microphoneLost, .microphoneBusy, .noSound, .lowMemory, .secure:
            end(.failed(Cause(rawValue: message.word.rawValue) ?? .unknown))
        }
    }

    /// Text from the input method. False: it is not taken.
    public func insert(_ text: String) -> Bool {
        guard step == .running, inserted == nil, !text.isEmpty else { return false }
        inserted = text
        finish()
        return true
    }
    /// It worked when the text is in the box and the input method says that it wrote it.
    private func finish() {
        if heardText, let inserted {
            step = .idle
            stopTimers()
            show(.success(inserted))
        } else { wait(Self.insertLimit) }
    }

    // MARK: Ends

    private func stopTimers() { limit?.cancel(); again?.cancel(); limit = nil; again = nil }
    private func end(_ state: State) {
        step = .idle
        asking = false
        stopTimers()
        stage?.closeBox()
        show(state)
    }
    private func fail(_ cause: Cause) {
        // Nothing may go on listening behind a screen that says it did not work.
        if step == .waiting || step == .running { stage?.send(.end, number: mark.number) }
        end(.failed(cause))
    }
    private func leave() {
        if step == .waiting || step == .running { stage?.send(.end, number: mark.number) }
        step = .idle
        asking = false
        stopTimers()
        stage?.closeBox()
    }
    private func endCheck() { if checking != nil { checking = nil; stopTimers() } }
    private func show(_ next: State) {
        guard next != state else { return }
        state = next
        stage?.show(next)
    }
}

/// When the practice screen opens by itself: once after Keyboard setup, or at the next ordinary
/// opening of the app when macOS could not use the keyboard yet.
public struct VoicePracticeOffer {
    public enum Setup: Equatable, Sendable { case ready, later, notAdded }
    public static let seenKey = "neptypeVoicePracticeSeen", pendingKey = "neptypeVoicePracticePending"
    private let defaults: UserDefaults
    public init(_ defaults: UserDefaults) { self.defaults = defaults }

    /// `asked`: the person chose Practice voice typing, so it does not matter that they saw it before.
    public func opens(after setup: Setup, asked: Bool) -> Bool {
        guard setup != .notAdded, asked || !defaults.bool(forKey: Self.seenKey) else { return false }
        if setup == .later { defaults.set(true, forKey: Self.pendingKey) }
        return setup == .ready
    }
    public func opensNow(keyboardReady: Bool) -> Bool { keyboardReady && defaults.bool(forKey: Self.pendingKey) }
    public func shown() {
        defaults.set(true, forKey: Self.seenKey)
        defaults.removeObject(forKey: Self.pendingKey)
    }
}

extension VoiceInstallation {
    /// What the input method that the app carries says and holds. The app has no voice library to ask.
    public init(inputMethod: URL, architecture: String, system: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion) {
        self.init()
        let contents = inputMethod.appendingPathComponent("Contents")
        let data = try? Data(contentsOf: contents.appendingPathComponent("Info.plist"))
        let info = data.flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) } as? [String: Any] ?? [:]
        supported = (info["NepTypeVoiceArchitectures"] as? [String] ?? []).contains(architecture)
        minimumSystem = info["NepTypeVoiceMinimumSystem"] as? String ?? "13.0"
        self.system = [system.majorVersion, system.minorVersion, system.patchVersion]
        let files = ["Resources/voice-model.bin"] + (architecture == "x86_64" ? ["Frameworks/libcactus.dylib"] : [])
        filesPresent = files.allSatisfy { FileManager.default.isReadableFile(atPath: contents.appendingPathComponent($0).path) }
    }
}

/// The English texts of shared/voice/strings.json with the Mac's words filled in. The smoke test
/// writes them to a file that shared/voice/check.py compares with the shared ones.
public enum VoicePracticeText {
    public static let values = ["device": "Mac", "press": "Click", "settings": "System Settings", "mic_app": "NepType Nepali", "mic_path": "System Settings",
                                "keyboard": "NepType Nepali", "trigger": "Select NepType Nepali, then press Option-V and speak."]
    public static let all = [
        "title": "Try voice typing", "beta": "Beta", "instruction": "Click the microphone and speak.", "say_this": "Say this", "sentence": "म आज office जान्छु",
        "start": "Click to speak", "start_label": "Start voice typing", "stop_label": "Stop voice typing", "text_box": "Your words appear here",
        "getting_ready": "Getting ready…", "listening": "Listening. Click to stop.", "writing": "Writing your words…", "privacy": "Your voice never leaves your Mac",
        "not_now": "Not now", "next": "Next", "done": "Done", "success_title": "It works", "success_text": "You just typed with your voice.", "try_again": "Try again",
        "use_title": "Use it in any app", "use_text": "Select NepType Nepali, then press Option-V and speak.",
        "quiet_title": "We didn’t hear anything", "quiet_tip_computer": "Move a little closer to the microphone and speak normally.", "quiet_again": "Click to try again",
        "mic_off_title": "Microphone is off", "mic_off_text": "To use voice typing, turn on Microphone for NepType Nepali in System Settings.", "open_settings": "Open System Settings",
        "unavailable_title": "Voice typing isn’t available right now", "unavailable_text": "You can go on. Typing works as usual.", "failed_title": "That didn’t work",
        "no_mic_title": "No microphone found", "no_mic_tip": "Connect a microphone, then try again.",
        "mic_lost_title": "The microphone was disconnected", "mic_lost_tip": "Connect it again, then try again.",
        "mic_busy_title": "Another app is using the microphone", "mic_busy_tip": "Close that app, then try again.",
        "no_sound_title": "The sound system can’t be reached", "no_sound_tip": "Check your Mac’s sound settings, then try again.",
        "low_memory_title": "Not enough free memory", "low_memory_tip": "Close some apps, then try again.",
        "secure_title": "Another app is keeping the keyboard private", "secure_tip": "Leave the password field or close that app, then try again.",
        "keyboard_title": "Your Mac didn’t switch to NepType Nepali", "keyboard_tip": "Choose it in the input menu, then try again.",
        "settings_title": "Voice typing", "settings_text": "Select NepType Nepali, then press Option-V and speak.", "settings_practice": "Practice voice typing",
        "settings_loanwords": "English words in English", "settings_digits": "Numbers as digits"
    ]
    public static subscript(_ key: String) -> String { all[key]! }
    /// Title and tip of the box that says why there is no text.
    public static func notice(_ state: VoicePracticeScreen.State) -> (title: String, tip: String?)? {
        switch state {
        case .quiet: (self["quiet_title"], self["quiet_tip_computer"])
        case .microphoneOff: (self["mic_off_title"], self["mic_off_text"])
        case .unavailable: (self["unavailable_title"], self["unavailable_text"])
        case .failed(let cause): (self[cause.rawValue + "_title"], all[cause.rawValue + "_tip"])
        default: nil
        }
    }
}
