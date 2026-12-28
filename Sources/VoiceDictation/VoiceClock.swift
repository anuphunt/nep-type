import Foundation

/// Time and threads, so the tests can run a dictation without waiting.
public protocol VoiceSchedule: AnyObject, Sendable {
    @MainActor func after(_ seconds: Double, _ work: @escaping @MainActor @Sendable () -> Void) -> VoiceTimer
    /// One serial queue for everything slow in the voice library.
    func background(_ work: @escaping @Sendable () -> Void)
    func main(_ work: @escaping @MainActor @Sendable () -> Void)
}
@MainActor public protocol VoiceTimer: AnyObject { func cancel() }
