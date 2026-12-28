import Foundation

/// The loaded model. A voice session and the practice page share it: it is loaded for the first
/// of them and unloaded after the last.
@MainActor final class VoiceModel {
    enum User { case session, practice }
    /// A load or a recognition that takes longer counts as failed.
    static let limit = 20.0

    let library: VoiceLibrary, isSupported: Bool, identifier: String
    let schedule: VoiceSchedule, clock: @MainActor () -> Double, shared: VoiceShared
    private let unload: @Sendable () -> Void
    private var users: Set<User> = []
    private var loaded = false, generation = 0
    /// Who has a phrase open: the library allows one at a time.
    var speaker: User?
    /// A recognition ran over its limit and has not returned.
    var isStuck = false
    /// The load failed since the app started.
    private(set) var hasFailed = false

    init(library: VoiceLibrary, isSupported: Bool, identifier: String, schedule: VoiceSchedule, shared: VoiceShared,
         clock: @escaping @MainActor () -> Double, unload: @escaping @Sendable () -> Void) {
        self.library = library; self.isSupported = isSupported; self.identifier = identifier; self.schedule = schedule
        self.shared = shared; self.clock = clock; self.unload = unload
    }

    /// `done` gets false for a failure or no answer in time, and the seconds of the load, or nil when none was needed.
    func load(for user: User, _ done: @escaping @MainActor (Bool, Double?) -> Void) {
        users.insert(user)
        if loaded { done(true, nil); return }
        generation += 1
        let mine = generation, began = clock(), library = library
        var answered = false
        func finish(_ code: Int32?) {
            guard !answered else { return }
            answered = true
            // Left or ended meanwhile: whoever left has queued the unload.
            guard mine == generation else { return }
            loaded = code == 0
            if code != 0 {
                hasFailed = true
                shared.loadFailed = true
                leave(user, force: true)
            }
            done(code == 0, clock() - began)
        }
        let timer = schedule.after(Self.limit) { finish(nil) }
        schedule.background { [schedule] in
            let code = library.load()
            schedule.main { timer.cancel(); finish(code) }
        }
    }

    func leave(_ user: User) { leave(user, force: false) }
    private func leave(_ user: User, force: Bool) {
        guard users.remove(user) != nil || force, users.isEmpty else { return }
        loaded = false
        generation += 1
        schedule.background(unload)
    }
}
