import SwiftUI
import UIKit

/// The app's real scene delegate, with everything it starts counted.
@MainActor private final class Start {
    let delegate = SceneDelegate(), fakes = Fakes(), scene: UIWindowScene
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("draft-\(UUID().uuidString)")
    var draftFile: URL { folder.appendingPathComponent("draft-v1.json") }
    var pads = 0, analytics = 0, asked = 0, order: [String] = [], events: [String] = [], reports: [(id: String, report: [String: String])] = []
    var pad: WelcomeViewController? { delegate.window?.rootViewController as? WelcomeViewController }

    init(_ run: Run, firstTime: Bool = false) {
        scene = run.scene
        let defaults = fakes.defaults
        if !firstTime { defaults.set(true, forKey: "neptype.keyboardSetupPresented.v2") }
        AppAnalytics.shared = AppAnalytics(defaults: defaults, send: { [weak self] event, _, _ in self?.events.append(event) })
        delegate.readAppearance = { [weak self] in self?.order.append("appearance") }
        delegate.startAnalytics = { [weak self] in self?.analytics += 1; self?.order.append("analytics") }
        delegate.words = fakes.updates()
        delegate.makePad = { [unowned self] in
            pads += 1
            return WelcomeViewController(setupDefaults: defaults, keyboardSetup: KeyboardSetup(defaults: defaults, activeModes: { 2 }), openPrompts: false,
                                         updates: UpdateCheck(defaults: defaults, fetch: { [weak self] done in self?.asked += 1; done(0, nil) }),
                                         savedReports: { [weak self] in self?.reports ?? [] }, removeSavedReport: { [weak self] id in self?.reports.removeAll { $0.id == id } },
                                         experience: LocalExperience(defaults: defaults, directory: folder))
        }
        delegate.scene(scene, willConnectTo: run.session, options: run.options)
    }
    func save(_ draft: LocalExperience.Draft) {
        try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try! JSONEncoder().encode(draft).write(to: draftFile)
    }
    func lock(_ on: Bool) { try? FileManager.default.setAttributes([.posixPermissions: on ? 0 : 0o600], ofItemAtPath: draftFile.path) }
    func toFront() { delegate.sceneWillEnterForeground(scene); delegate.sceneDidBecomeActive(scene) }
    func end() { delegate.window?.isHidden = true; delegate.window = nil }
}

extension Run {
    private static let pending = "neptype.analytics.pendingWords"

    /// iOS starts the app for a word check while the phone is locked. The person opens it later.
    func backgroundStart() async {
        have(nil)
        let start = Start(self)
        start.save(.init(source: "haina qwxqz", mode: "allNepali", choices: [0: "होइन"]))
        let draft = try! Data(contentsOf: start.draftFile)
        start.lock(true)
        check("the draft cannot be read", (try? Data(contentsOf: start.draftFile)) == nil)
        start.fakes.defaults.set(3, forKey: Self.pending)
        start.delegate.sceneDidEnterBackground(scene)
        await wait(0.6) // longer than the pad waits before it saves a draft
        check("no pad is made", start.pads == 0 && start.delegate.window == nil)
        check("analytics is not started and nothing is sent", start.analytics == 0 && start.events.isEmpty)
        check("the appearance is not picked", start.order.isEmpty)
        check("Apple is not asked for the app's version", start.asked == 0)
        start.lock(false)
        check("the draft is as it was", (try? Data(contentsOf: start.draftFile)) == draft)
        check("the finished words still wait to be counted", start.fakes.defaults.integer(forKey: Self.pending) == 3)

        have(signed(1)) // what the background check saved
        start.toFront()
        check("the pad is made once it comes to the front", start.pads == 1 && start.analytics == 1 && start.asked >= 1)
        check("the appearance is picked before analytics starts", start.order == ["appearance", "analytics"])
        check("it uses the words saved meanwhile", settled == 1)
        await until { output(start.pad).contains("नेप्टाइप") }
        check("the pad has the draft", input(start.pad)?.text == "haina qwxqz" && output(start.pad) == "होइन नेप्टाइप")
        check("and its mode", (part("language-switch", of: start.pad) as UISegmentedControl?)?.selectedSegmentIndex == 1)
        check("the finished words are counted now", start.events.contains("neptype_ios_words_typed"))
        start.delegate.sceneDidEnterBackground(scene)
        let kept = (try? Data(contentsOf: start.draftFile)).flatMap { try? JSONDecoder().decode(LocalExperience.Draft.self, from: $0) }
        check("the draft is still saved when the person leaves", kept?.source == "haina qwxqz" && kept?.mode == "allNepali" && kept?.choices == [0: "होइन"])
        start.toFront()
        check("coming back makes no second pad", start.pads == 1 && start.analytics == 1)
        start.end()
    }

    /// Links from the keyboard, before and after there is a pad.
    func links() async {
        have(nil)
        check("voice typing works in this host", AppVoice.isOffered)
        for (name, link) in [("voice", "neptype://voice"), ("my words", "neptype://my-words")] {
            func isOpen(_ page: UIViewController?) -> Bool { name == "voice" ? page is VoiceScreen : page is MyWordsPage }
            for early in [true, false] {
                let start = Start(self), title = "\(name), \(early ? "before" : "after") the pad"
                if early { start.delegate.open([URL(string: link)!]); check(title + ": nothing is made for it", start.pads == 0) }
                start.toFront()
                if !early { start.delegate.open([URL(string: link)!]) }
                await until { isOpen(start.pad?.presentedViewController) }
                check(title + ": its page opens", isOpen(start.pad?.presentedViewController))
                await until { start.pad?.presentedViewController?.isBeingPresented == false }
                await withCheckedContinuation { done in start.pad!.dismiss(animated: false) { done.resume() } }
                start.toFront()
                await wait(0.4)
                check(title + ": it opens once", start.pad?.presentedViewController == nil)
                start.end()
            }
        }
        let start = Start(self)
        start.delegate.open([URL(string: "neptype://other")!])
        start.toFront()
        await wait(0.4)
        check("another address opens nothing", start.pads == 1 && start.pad?.presentedViewController == nil)
        start.end()
    }

    /// Starts by the person.
    func starts() async {
        have(nil)
        let plain = Start(self)
        plain.toFront()
        await until { plain.pad?.viewIfLoaded?.window != nil }
        check("without a draft the pad is empty", plain.pads == 1 && input(plain.pad)?.text == "" && plain.events.first == "neptype_ios_app_opened")
        plain.end()

        let draft = Start(self)
        draft.save(.init(source: "namaste", mode: "nepali", choices: [:]))
        draft.toFront()
        await until { output(draft.pad) == "नमस्ते" }
        check("with a draft the pad has it", input(draft.pad)?.text == "namaste" && output(draft.pad) == "नमस्ते")
        draft.end()

        let first = Start(self, firstTime: true)
        first.toFront()
        await until { first.pad?.presentedViewController is KeyboardSetupViewController }
        check("the first start shows the setup guide", first.pad?.presentedViewController is KeyboardSetupViewController)
        first.end()

        let report = Start(self)
        report.reports = [("1", ["kind": "word", "typed": "jharna", "gave": "झर्न", "version": "1.0", "words": "41"])]
        report.toFront()
        await until { report.pad?.viewIfLoaded?.window != nil }
        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        await until { report.pad?.presentedViewController is UIHostingController<WordReportForm> }
        let form = report.pad?.presentedViewController as? UIHostingController<WordReportForm>
        check("a report saved in the keyboard opens", form?.rootView.model.typed == "jharna" && form?.rootView.model.words == 41 && report.reports.isEmpty)
        report.end()

        let slow = Start(self)
        slow.fakes.neverAnswers = true
        slow.delegate.words = slow.fakes.updates()
        slow.toFront()
        await until { slow.pad?.viewIfLoaded?.window != nil && slow.fakes.fetches == 1 }
        check("the pad does not wait for a word check", slow.pad?.view.window != nil && slow.fakes.held == 1 && slow.fakes.ended == 0)
        slow.end()
    }

    // MARK: Nothing lost

    private var keptDefaults: UserDefaults { quiet("wordshost.kept", new: false) }
    private var keptFolder: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("kept") }
    private var keptPad: WelcomeViewController {
        show(WelcomeViewController(setupDefaults: keptDefaults, keyboardSetup: KeyboardSetup(defaults: keptDefaults, activeModes: { 2 }), openPrompts: false,
                                   experience: LocalExperience(defaults: keptDefaults, directory: keptFolder)))
    }
    /// What is stored for the person, as text.
    private var stored: [String: String] {
        let mine = folder.deletingLastPathComponent().appendingPathComponent("MyWords/my-words.json"), own = UserDefaults.standard
        return ["my words": (try? String(contentsOf: mine, encoding: .utf8)) ?? "none", "learned in the keyboard": own.string(forKey: KeyboardViewController.learnedKey) ?? "none",
                "learned in the pad": keptDefaults.string(forKey: "neptype.experience.v1.learned") ?? "none",
                "settings": "\(own.object(forKey: KeyboardViewController.keyPreviewKey) ?? "none") \(own.string(forKey: KeyboardViewController.nepaliModeKey) ?? "none")"]
    }

    func beforeUpdate() async {
        have(signed(1))
        UserDefaults().removePersistentDomain(forName: "wordshost.kept")
        try? FileManager.default.removeItem(at: keptFolder)
        let mine = MyWords.shared()
        _ = mine.change(removing: "qwxqz")
        check("My words has an entry", mine.change(saving: .init(roman: "qwxqz", word: "साथी")) == nil)
        MyWords.current = [:]
        UserDefaults.standard.removeObject(forKey: KeyboardViewController.learnedKey)
        let learned = LearnedChoices(key: KeyboardViewController.learnedKey), experience = LocalExperience(defaults: keptDefaults, directory: keptFolder)
        for _ in 0..<2 {
            learned.pick("qwxqk", value: "फल", language: .nepali, keyboard: true)
            experience.remember("qwxqk", value: "फल", candidates: ["फूल", "फल"])
        }
        check("a word is learned in both", learned.preferences["qwxqk"] == "फल" && experience.spellings["qwxqk"] == "फल")
        UserDefaults.standard.set(false, forKey: KeyboardViewController.keyPreviewKey)
        UserDefaults.standard.set("nepali", forKey: KeyboardViewController.nepaliModeKey)

        let pad = keptPad
        await until { pad.viewIfLoaded?.window != nil }
        type("haina qwxqt", in: pad)
        input(pad)?.selectedRange = NSRange(location: 2, length: 0)
        func choice() -> UIButton? { (0..<8).compactMap { part("candidate-\($0)", of: pad) as UIButton? }.first { $0.accessibilityLabel == "Choose suggestion होइन" } }
        await until { choice() != nil }
        choice()?.sendActions(for: .touchUpInside)
        await until { output(pad) == "होइन कमल" }
        check("the pad has a chosen and an unchosen word", output(pad) == "होइन कमल" && settled == 1)
        let undo = input(pad)?.undoManager?.canUndo
        pad.openMyWords()
        await until { (pad.presentedViewController as? MyWordsPage)?.isBeingPresented == false }
        let list = (pad.presentedViewController as? MyWordsPage)?.list
        list?.open(spelling: "sujal")
        await until { list?.form?.viewIfLoaded?.window != nil }
        let word: UITextField? = part("my-words-word", of: list?.form)
        word?.text = "सुज"

        check("a newer file is saved", EngineWords.save(signed(2), in: folder) == .saved)
        await wait(0.3)
        check("the unsaved My words form is as it was", word != nil && word?.text == "सुज" && list?.form?.hasChanges == true && word?.window != nil)
        check("undo in the pad is as it was", undo == true && input(pad)?.undoManager?.canUndo == true)
        check("the pad's text is as it was", input(pad)?.text == "haina qwxqt" && output(pad) == "होइन कमल")
        check("the words in use are the first ones", settled == 1)
        pad.flushDraft()
        check("everything is stored", !stored.values.contains("none"))
        keptDefaults.set(stored, forKey: "stored")
        keptDefaults.synchronize()
    }
    func afterUpdate() async {
        let pad = keptPad
        check("the new words are in use", settled == 2)
        await until { output(pad) == "होइन कलम" }
        check("the Roman text is the same", input(pad)?.text == "haina qwxqt")
        check("the chosen spelling stays and the other word has the new one", output(pad) == "होइन कलम")
        check("the mode is the same", (part("language-switch", of: pad) as UISegmentedControl?)?.selectedSegmentIndex == 0)
        func words(_ roman: String) -> [String] { var session = InputSession(); _ = session.append(roman); return session.candidates }
        MyWords.current = [:]
        InputSession.learned = [:]
        check("the new words no longer offer the chosen spelling", !words("haina").contains("होइन") && words("haina").contains("हैन"))
        check("they put another word first for the My words entry", words("qwxqz").first == "नेपटाइप")
        check("they still offer the learned word, second", words("qwxqk").first == "फूल" && words("qwxqk").contains("फल"))
        let keyboard = KeyboardViewController()
        keyboard.loadViewIfNeeded()
        check("the My words entry comes first in the keyboard", words("qwxqz").first == "साथी")
        check("the learned word comes first in the keyboard", words("qwxqk").first == "फल")
        withExtendedLifetime(keyboard) {}
        let before = keptDefaults.dictionary(forKey: "stored") as? [String: String]
        for (name, text) in stored { check("unchanged: \(name)", before?[name] == text) }
    }

    // MARK: Measuring

    func seed() async { have(signed(1)) }
    func clear() async { have(nil) }
    /// The first keyboard of a process, with the file the start before left.
    func measure() async {
        let start = DispatchTime.now().uptimeNanoseconds
        let keyboard = KeyboardViewController()
        let made = DispatchTime.now().uptimeNanoseconds
        keyboard.loadViewIfNeeded()
        let shown = DispatchTime.now().uptimeNanoseconds
        await wait(1)
        var info = task_vm_info_data_t(), count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        _ = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) } }
        print(String(format: "MEASURE revision %d created %.1f ms, with view %.1f ms, memory %.1f MB, most %.1f MB", settled, Double(made - start) / 1e6, Double(shown - start) / 1e6,
                     Double(info.phys_footprint) / 1_048_576, Double(info.ledger_phys_footprint_peak) / 1_048_576))
        withExtendedLifetime(keyboard) {}
    }
}
