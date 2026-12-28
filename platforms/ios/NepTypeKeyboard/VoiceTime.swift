import Foundation

/// Real time, and one queue for slow work.
final class VoiceTime: VoiceSchedule {
    private final class Wait: VoiceTimer {
        let timer: Timer
        init(_ timer: Timer) { self.timer = timer }
        func cancel() { timer.invalidate() }
    }
    private let queue = DispatchQueue(label: "voice", qos: .userInitiated)
    @MainActor func after(_ seconds: Double, _ work: @escaping @MainActor @Sendable () -> Void) -> VoiceTimer {
        let timer = Timer(timeInterval: seconds, repeats: false) { _ in MainActor.assumeIsolated { work() } }
        RunLoop.main.add(timer, forMode: .common)
        return Wait(timer)
    }
    func background(_ work: @escaping @Sendable () -> Void) { queue.async(execute: work) }
    func main(_ work: @escaping @MainActor @Sendable () -> Void) { DispatchQueue.main.async { MainActor.assumeIsolated { work() } } }
}
