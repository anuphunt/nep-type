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

    private var waiting: [(user: User, began: Double, done: @MainActor (Bool, Double?) -> Void)] = []

    /// `done` gets false for a failure or no answer in time, and the seconds of the load, or nil when none was needed.
    /// It is not called for a user who has left meanwhile.
    func load(for user: User, _ done: @escaping @MainActor (Bool, Double?) -> Void) {
        users.insert(user)
        if loaded { done(true, nil); return }
        waiting.append((user, clock(), done))
        guard waiting.count == 1 else { return }
        generation += 1
        let mine = generation, library = library
        let timer = schedule.after(Self.limit) { [weak self] in self?.loaded(nil, mine) }
        schedule.background { [weak self, schedule] in
            let code = library.load()
            schedule.main { [weak self] in timer.cancel(); self?.loaded(code, mine) }
        }
    }
    private func loaded(_ code: Int32?, _ mine: Int) {
        // Left or timed out meanwhile: whoever did that has queued the unload.
        guard mine == generation else { return }
        generation += 1
        let told = waiting
        waiting = []
        loaded = code == 0
        if code != 0 {
            hasFailed = true
            shared.loadFailed = true
            users = []
            schedule.background(unload)
        }
        for item in told { item.done(code == 0, clock() - item.began) }
    }

    func leave(_ user: User) {
        waiting.removeAll { $0.user == user }
        guard users.remove(user) != nil, users.isEmpty else { return }
        waiting = []
        loaded = false
        generation += 1
        schedule.background(unload)
    }
}
