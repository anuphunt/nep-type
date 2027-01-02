import CNepTypeEngine
import UIKit

@main final class WordsHost: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = WordsScene.self
        return configuration
    }
}

final class WordsScene: UIResponder, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        let windowScene = scene as! UIWindowScene
        Task { @MainActor in
            let name = CommandLine.arguments.last ?? ""
            let run = Run(windowScene, session, options)
            if let test = Run.cases[name] { await test(run)() } else { run.check("the case exists", false) }
            let failed = run.results.filter { !$0.value }.count
            try? JSONSerialization.data(withJSONObject: run.results).write(to: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("words-\(name).json"))
            print("WORDS \(name): \(run.results.count) checks, \(failed) failed")
            exit(failed == 0 ? 0 : 1)
        }
    }
}

/// One start of the program.
@MainActor final class Run {
    static let cases: [String: (Run) -> () async -> Void] = [
        "keyboard": Run.keyboard, "pad": Run.pad, "missing": Run.missing, "damaged": Run.damaged, "unreadable": Run.unreadable,
        "second-keyboard": Run.secondKeyboard, "no-group": Run.noGroup,
        "due": Run.due, "results": Run.results, "runs": Run.runs, "opened": Run.opened, "folder": Run.folderAndFile, "requests": Run.requests,
        "fetch": Run.fetch, "fetched": Run.fetched, "background-start": Run.backgroundStart, "links": Run.links, "starts": Run.starts,
        "before-update": Run.beforeUpdate, "after-update": Run.afterUpdate,
        // Not checks: run.sh measure
        "seed": Run.seed, "clear": Run.clear, "measure": Run.measure
    ]
    let scene: UIWindowScene, session: UISceneSession, options: UIScene.ConnectionOptions
    private(set) var results: [String: Bool] = [:]
    private var windows: [UIWindow] = []
    init(_ scene: UIWindowScene, _ session: UISceneSession, _ options: UIScene.ConnectionOptions) { self.scene = scene; self.session = session; self.options = options }

    func check(_ name: String, _ passed: Bool) {
        results[name] = passed && (results[name] ?? true)
        if !passed { print("CHECK FAIL \(name)"); fflush(stdout) }
    }

    func wait(_ seconds: Double) async { try? await Task.sleep(nanoseconds: UInt64(seconds * 1e9)) }
    func until(_ condition: () -> Bool) async {
        for _ in 0..<500 where !condition() { await wait(0.02) }
    }
    func show(_ pad: WelcomeViewController) -> WelcomeViewController {
        let window = UIWindow(windowScene: scene)
        window.rootViewController = pad
        window.makeKeyAndVisible()
        windows.append(window)
        return pad
    }
    /// Settings of someone who has seen the setup guide.
    func quiet(_ suite: String = "wordshost.quiet", new: Bool = true) -> UserDefaults {
        let defaults = UserDefaults(suiteName: suite)!
        if new { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "neptype.keyboardSetupPresented.v2")
        return defaults
    }
    func part<Part: UIView>(_ id: String, of page: UIViewController?) -> Part? {
        func all(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(all) }
        return page.flatMap { all($0.view).first { $0.accessibilityIdentifier == id } as? Part }
    }
    func input(_ pad: WelcomeViewController?) -> UITextView? { part("roman-input", of: pad) }
    func output(_ pad: WelcomeViewController?) -> String { (part("nepali-output", of: pad) as UITextView?)?.text ?? "" }
    func type(_ text: String, in pad: WelcomeViewController) {
        input(pad)?.becomeFirstResponder()
        input(pad)?.insertText(text)
    }

    /// Where the app and the keyboard look, worked out as they do. Asking for it uses no engine.
    var folder: URL { EngineWords.folder! }
    var file: URL { folder.appendingPathComponent("words.txt") }
    func signed(_ revision: Int) -> Data { try! Data(contentsOf: Bundle.main.url(forResource: "words-\(revision)", withExtension: "txt")!) }
    /// The saved file as it is before this start, put there without the engine.
    func have(_ data: Data?) {
        let files = FileManager.default
        try? files.removeItem(at: folder)
        guard let data else { return }
        try! files.createDirectory(at: folder, withIntermediateDirectories: true)
        try! data.write(to: file)
    }
    /// The words this process has settled on. Asked of the engine itself, as `EngineWords.revision`
    /// would load the saved words first. Asking settles the built-in words if nothing did before.
    var settled: Int64 { neptype_words_revision() }

    // MARK: Loading saved words

    func keyboard() async {
        check("the words are in the App Group", folder.path.contains("/Shared/AppGroup/") && folder.lastPathComponent == "Words")
        have(signed(1))
        let keyboard = KeyboardViewController()
        check("a keyboard that was only created uses the saved words", settled == 1)
        withExtendedLifetime(keyboard) {}
        var session = InputSession()
        _ = session.append("qwxqz")
        check("it offers a word only the saved words have", session.candidates.contains("नेप्टाइप"))
    }
    func pad() async {
        have(signed(1))
        let pad = WelcomeViewController()
        check("a pad that was only created uses the saved words", settled == 1)
        withExtendedLifetime(pad) {}
    }
    private func builtIn(_ what: String) {
        _ = KeyboardViewController()
        check("a keyboard with \(what) uses the built-in words", settled == 0)
        var session = InputSession()
        _ = session.append("namaste")
        check("it types with \(what)", session.candidates.contains("नमस्ते"))
    }
    func missing() async { have(nil); builtIn("no saved file") }
    func damaged() async {
        var data = signed(1)
        data[data.count / 2] ^= 1
        have(data)
        builtIn("a damaged file")
    }
    func unreadable() async {
        have(signed(1))
        try! FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)
        check("the file cannot be read", (try? Data(contentsOf: file)) == nil)
        builtIn("an unreadable file")
    }
    /// A good file is there, but the app does not say where.
    func noGroup() async {
        let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.app.neptype.wordshost")!
        let words = group.appendingPathComponent("Words", isDirectory: true)
        try? FileManager.default.createDirectory(at: words, withIntermediateDirectories: true)
        try! signed(1).write(to: words.appendingPathComponent("words.txt"))
        check("an app without an App Group has no words folder", EngineWords.folder == nil)
        builtIn("no App Group")
    }
    func secondKeyboard() async {
        have(signed(1))
        _ = KeyboardViewController()
        check("newer words are saved meanwhile", EngineWords.save(signed(2), in: folder) == .saved)
        _ = KeyboardViewController()
        check("a second keyboard in the same process keeps the first words", settled == 1)
    }
}
