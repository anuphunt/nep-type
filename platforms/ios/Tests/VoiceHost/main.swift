import UIKit

@main final class VoiceHost: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = VoiceScene.self
        return configuration
    }
}

final class VoiceScene: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var results: [String: Bool] = [:]
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        let window = UIWindow(windowScene: scene as! UIWindowScene)
        window.rootViewController = UIViewController()
        window.overrideUserInterfaceStyle = .dark
        window.makeKeyAndVisible()
        self.window = window
        Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { _ in MainActor.assumeIsolated { self.run() } }
    }
    private func check(_ name: String, _ passed: Bool) {
        results[name] = passed && results[name] ?? true
        if !passed { print("CHECK FAIL \(name)"); fflush(stdout) }
    }
    private func run() {
        LogicChecks(check: check).run()
        ScreenChecks(window!, check).run()
        ModelChecks(check).run()
        let folder = URL(fileURLWithPath: NSTemporaryDirectory())
        let failed = results.filter { !$0.value }.map(\.key).sorted()
        let texts = VoiceTexts()
        let output: [String: Any] = ["passed": failed.isEmpty, "failed": failed, "count": results.count,
                                     "events": LogicChecks.events.map { ["event": "voice_dictation", "properties": $0] },
                                     "texts": ["values": ["device": texts.device, "press": "Tap", "settings": "Settings", "mic_app": "NepType", "mic_path": "Settings"],
                                               "texts": texts.texts, "unused": VoiceTexts.unused]]
        try? JSONSerialization.data(withJSONObject: output, options: [.prettyPrinted, .sortedKeys]).write(to: folder.appendingPathComponent("voice-host.json"))
        print("VOICE HOST \(results.count) checks, \(failed.count) failed")
        exit(failed.isEmpty ? 0 : 1)
    }
}
