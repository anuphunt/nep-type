import ImageIO
import UIKit

/// One still picture of a keyboard demo. A demo is a short list of these, shown one
/// after another like a flip book, so each can be read and checked on its own.
struct DemoFrame {
    enum Keyboard { case system, nepType }
    enum Mode: Int {
        case mixed, allNepali, english
        var name: String { ["Nepali + EN", "All Nepali", "English"][rawValue] }
        var short: String { ["ने+EN", "ने", "EN"][rawValue] }
    }
    struct Report {
        var chips: [String]
        var picked: String?
        var thanks = false
        var gave = "साथी"
    }
    var seconds: TimeInterval = 0.3
    /// Text in the message field. Empty shows the placeholder.
    var field = ""
    /// The part of `field` still being typed, drawn underlined.
    var typing: String?
    var keyboard = Keyboard.nepType
    var mode = Mode.mixed
    var modePressed = false
    var suggestions: [String]?
    var chosen = 1
    /// 0 is the plain down arrow; 1 and 2 are the two halves of its pulse.
    var pulse = 0
    var list: [String]?
    var listPicked: String?
    var reportRowBoxed = false
    var report: Report?
    var hitKey: Character?
    var globeHeld = false
    var menu = false
    var menuPicked = false
    /// Where the finger is, by the name of the thing it touches.
    var finger: String?
    var touching = true
}

/// What a demo plays, the frame shown when motion is reduced, and what VoiceOver says for it.
struct DemoScript {
    let frames: [DemoFrame]
    let still: Int
    let hasField: Bool
    let summary: String

    /// Hold the globe key, choose NepType, and the NepType keyboard appears.
    static let globe: DemoScript = {
        var system = DemoFrame(seconds: 1, keyboard: .system)
        var frames = [system]
        system.seconds = 0.5; system.finger = "rest"; system.touching = false
        frames.append(system)
        system.finger = "globe"; system.touching = true; system.globeHeld = true
        frames.append(system)
        system.seconds = 0.9; system.menu = true
        frames.append(system)
        system.finger = "menu"; system.menuPicked = true
        frames.append(system)
        frames.append(DemoFrame(seconds: 2))
        return DemoScript(frames: frames, still: 4, hasField: false,
                          summary: "Hold the globe key at the bottom left of the keyboard, then choose NepType from the list.")
    }()

    /// Tapping the mode name steps through the three modes.
    static let modes: DemoScript = {
        let texts = ["आज meeting छ", "आज मिटिङ छ", "aaja meeting chha"]
        var frames: [DemoFrame] = []
        for (index, text) in texts.enumerated() {
            let mode = DemoFrame.Mode(rawValue: index)!
            frames.append(DemoFrame(seconds: 1.8, field: text, mode: mode))
            frames.append(DemoFrame(seconds: 0.6, field: text, mode: mode, modePressed: true, finger: "mode"))
        }
        return DemoScript(frames: frames, still: 0, hasField: true,
                          summary: "Tapping the mode name at the top of the keyboard steps through Nepali + EN, All Nepali and English.")
    }()

    /// Typing "bholi bhetau", opening the full list and choosing another word.
    static let choices: DemoScript = {
        var frames = [DemoFrame(seconds: 0.8)]
        frames += typed([("b", ["“b”", "बी॰", "ब"]), ("bh", ["“bh”", "भ", "बह"]), ("bho", ["“bho”", "भो", "भ"]),
                         ("bhol", ["“bhol”", "भोल", "भल"]), ("bholi", ["“bholi”", "भोलि", "भोली"])], before: "", chosen: [1, 1, 1, 1, 1])
        frames.append(DemoFrame(seconds: 0.5, field: "भोलि ", hitKey: " "))
        frames += typed([("b", ["“b”", "बी॰", "ब"]), ("bh", ["“bh”", "भ", "बह"]), ("bhe", ["“bhe”", "भे", "भ"]),
                         ("bhet", ["“bhet”", "भेट", "भेट्"]), ("bheta", ["“bheta”", "भेट", "भेटा"]), ("bhetau", ["“bhetau”", "भेटौँ", "भेटौ"])],
                        before: "भोलि ", chosen: [1, 1, 1, 1, 1, 1])
        var bar = DemoFrame(seconds: 0.6, field: "भोलि bhetau", typing: "bhetau", suggestions: ["“bhetau”", "भेटौँ", "भेटौ"])
        frames.append(bar)
        bar.seconds = 0.3
        for pulse in [1, 2, 1, 2] { bar.pulse = pulse; frames.append(bar) }
        bar.pulse = 1; bar.seconds = 0.6; bar.finger = "more"
        frames.append(bar)
        bar.pulse = 0; bar.finger = nil; bar.seconds = 1.2
        bar.list = ["भेटौँ", "भेटौ", "भेटाऊ", "भिटो", "भेतौ", "“bhetau”"]
        frames.append(bar)
        bar.seconds = 0.7; bar.listPicked = "भेटाऊ"; bar.finger = "word:भेटाऊ"
        frames.append(bar)
        frames.append(DemoFrame(seconds: 2.2, field: "भोलि भेटाऊ "))
        return DemoScript(frames: frames, still: frames.count - 3, hasField: true,
                          summary: "The down arrow at the right of the suggestions opens the full list of choices for the word.")
    }()

    /// Typing "sathi", opening the list, and saving a report for the word.
    static let report: DemoScript = {
        var frames = [DemoFrame(seconds: 0.8)]
        frames += typed([("s", ["“s”", "स", "श"]), ("sa", ["“sa”", "स", "सा"]), ("sat", ["“sat”", "सात", "सेट"]),
                         ("sath", ["“sath”", "साथ", "सात"]), ("sathi", ["“sathi”", "साथी", "साठी"])], before: "", chosen: [0, 0, 0, 1, 1])
        var word = DemoFrame(seconds: 0.7, field: "sathi", typing: "sathi", suggestions: ["“sathi”", "साथी", "साठी"])
        frames.append(word)
        word.finger = "more"
        frames.append(word)
        word.finger = nil; word.seconds = 1.3; word.reportRowBoxed = true
        word.list = ["साथी", "साठी", "सतही", "सथि", "“sathi”"]
        frames.append(word)
        word.seconds = 0.7; word.finger = "reportRow"
        frames.append(word)
        var form = DemoFrame(seconds: 1.3, field: "sathi", typing: "sathi")
        form.report = DemoFrame.Report(chips: ["साठी", "सतही", "सथि", "None of these"])
        frames.append(form)
        form.seconds = 0.8; form.report?.picked = "None of these"; form.finger = "word:None of these"
        frames.append(form)
        form.finger = "send"
        frames.append(form)
        form.finger = nil; form.seconds = 2.4; form.report?.thanks = true
        frames.append(form)
        return DemoScript(frames: frames, still: frames.count - 6, hasField: true,
                          summary: "Wrong word? Tell us is the last row of the full list. It asks what the word should be, then NepType opens your report ready to send.")
    }()

    /// One frame per letter, with what the engine suggests for the word so far.
    private static func typed(_ steps: [(String, [String])], before: String, chosen: [Int]) -> [DemoFrame] {
        steps.enumerated().map { index, step in
            DemoFrame(seconds: 0.32, field: before + step.0, typing: step.0, suggestions: step.1, chosen: chosen[index], hitKey: step.0.last)
        }
    }
}

/// A drawn keyboard that plays a `DemoScript` in a loop. It is a picture inside the
/// app's own page, never the real keyboard, so it looks the same whatever keyboard
/// is in use. With Reduce Motion on it shows one frame and does not move.
final class SetupDemoView: UIView {
    private static let width: CGFloat = 362
    private static let keyboardHeight: CGFloat = 270
    private var palette: ThemePalette { AppTheme.palette(traitCollection) }
    private var board: UIColor { palette.surface2 }
    private var keyColor: UIColor { palette.surface3 }
    private var quietKey: UIColor { palette.accentSoft }
    private var chip: UIColor { palette.chipBackground }
    private var muted: UIColor { palette.muted }
    private var tint: UIColor { palette.tint }
    private var ink: UIColor { palette.ink }

    private let script: DemoScript
    /// Called with each frame as it is shown, for text outside the picture that follows it.
    var onFrame: ((DemoFrame) -> Void)?
    private let canvas = UIView()
    private let scene = UIView()
    private let finger = UIImageView(image: UIImage(systemName: "hand.point.up.left.fill"))
    private let ripple = UIView()
    private var anchors: [String: CGPoint] = [:]
    private var index = 0
    private var shownIndex = 0
    private var pending: DispatchWorkItem?
    private var top: CGFloat { script.hasField ? 64 : 0 }
    private var canvasSize: CGSize { CGSize(width: Self.width, height: top + Self.keyboardHeight) }

    init(_ script: DemoScript) {
        self.script = script
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isAccessibilityElement = true
        accessibilityTraits = .image
        accessibilityLabel = script.summary
        backgroundColor = AppTheme.background
        layer.cornerRadius = 16
        layer.cornerCurve = .continuous
        clipsToBounds = true
        canvas.frame = CGRect(origin: .zero, size: canvasSize)
        scene.frame = canvas.bounds
        ripple.bounds = CGRect(x: 0, y: 0, width: 26, height: 26)
        ripple.layer.cornerRadius = 13
        ripple.backgroundColor = UIColor { traits in AppTheme.palette(traits).ink.withAlphaComponent(0.3) }
        finger.tintColor = AppTheme.ink
        finger.preferredSymbolConfiguration = .init(pointSize: 26)
        finger.sizeToFit()
        finger.layer.shadowOpacity = 0.7
        finger.layer.shadowRadius = 3
        finger.layer.shadowOffset = CGSize(width: 0, height: 2)
        for item in [scene, ripple, finger] { canvas.addSubview(item) }
        addSubview(canvas)
        heightAnchor.constraint(equalTo: widthAnchor, multiplier: canvasSize.height / canvasSize.width).isActive = true
        // iOS stops timers' work from showing while the app is off screen; start over on return.
        for name in [UIAccessibility.reduceMotionStatusDidChangeNotification, UIApplication.willEnterForegroundNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(restart), name: name, object: nil)
        }
        show(script.frames[script.still], animated: false)
        shownIndex = script.still
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let scale = bounds.width / Self.width
        canvas.transform = CGAffineTransform(scaleX: scale, y: scale)
        canvas.center = CGPoint(x: bounds.midX, y: bounds.midY)
    }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        restart()
    }
    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        if previous?.userInterfaceStyle != traitCollection.userInterfaceStyle {
            for view in scene.subviews { view.removeFromSuperview() }
            draw(script.frames[shownIndex])
        }
    }

    @objc private func restart() {
        pending?.cancel()
        guard window != nil else { return }
        if UIAccessibility.isReduceMotionEnabled {
            shownIndex = script.still
            show(script.frames[script.still], animated: false)
        } else {
            index = 0
            play()
        }
    }
    private func play() {
        let frame = script.frames[index]
        shownIndex = index
        show(frame, animated: true)
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.window != nil else { return }
            self.index = (self.index + 1) % self.script.frames.count
            self.play()
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + frame.seconds, execute: work)
    }

    /// Stops on the frame used when motion is reduced. For tests and pictures.
    func showStill() {
        pending?.cancel()
        shownIndex = script.still
        show(script.frames[script.still], animated: false)
    }

    private func show(_ frame: DemoFrame, animated: Bool) {
        for view in scene.subviews { view.removeFromSuperview() }
        anchors = [:]
        draw(frame)
        onFrame?(frame)
        guard let name = frame.finger, let point = anchors[name] else {
            finger.alpha = 0; ripple.alpha = 0
            return
        }
        // The symbol's fingertip is at its top left.
        let place = { self.finger.frame.origin = CGPoint(x: point.x - 5, y: point.y - 2) }
        if animated, finger.alpha > 0 { UIView.animate(withDuration: 0.25, animations: place) } else { place() }
        finger.alpha = 1
        ripple.center = point
        ripple.alpha = frame.touching ? 1 : 0
    }

    // MARK: Drawing

    @discardableResult
    private func box(_ frame: CGRect, _ color: UIColor, radius: CGFloat = 0, in parent: UIView? = nil) -> UIView {
        let view = UIView(frame: frame)
        view.backgroundColor = color
        view.layer.cornerRadius = radius
        view.layer.cornerCurve = .continuous
        (parent ?? scene).addSubview(view)
        return view
    }
    private func text(_ string: String, _ size: CGFloat, _ color: UIColor? = nil, weight: UIFont.Weight = .regular) -> UILabel {
        let label = UILabel()
        label.text = string
        label.font = .systemFont(ofSize: size, weight: weight)
        label.textColor = color ?? palette.ink
        label.sizeToFit()
        return label
    }
    private func symbol(_ name: String, _ size: CGFloat, _ color: UIColor? = nil) -> UIImageView {
        let image = UIImageView(image: UIImage(systemName: name))
        image.tintColor = color ?? palette.ink
        image.preferredSymbolConfiguration = .init(pointSize: size)
        image.sizeToFit()
        return image
    }
    private func put(_ item: UIView, at x: CGFloat, _ y: CGFloat, in parent: UIView? = nil) {
        item.center = CGPoint(x: x, y: y)
        (parent ?? scene).addSubview(item)
    }
    private func ring(_ view: UIView, _ width: CGFloat = 2) {
        view.layer.borderWidth = width
        view.themedBorder(AppTheme.ring, width: width)
    }
    /// A point a little right of and below the middle, where a finger would land.
    private func touch(_ frame: CGRect) -> CGPoint { CGPoint(x: frame.minX + frame.width * 0.62, y: frame.minY + frame.height * 0.72) }

    private func draw(_ frame: DemoFrame) {
        if script.hasField { drawField(frame) }
        box(CGRect(x: 0, y: top, width: Self.width, height: Self.keyboardHeight), board)
        if frame.report == nil, frame.list == nil { drawKeys(frame) }
        if let report = frame.report {
            drawReport(report, typed: frame.typing ?? "")
        } else {
            drawBar(frame)
            if let list = frame.list { drawList(list, frame) }
        }
        // The globe and the microphone sit under the keys on the iPhone, for every keyboard.
        let globe = CGPoint(x: 33, y: top + 253)
        if frame.globeHeld { box(CGRect(x: globe.x - 17, y: globe.y - 17, width: 34, height: 34), palette.lineStrong, radius: 17) }
        put(symbol("globe", 20), at: globe.x, globe.y)
        put(symbol("mic", 19), at: Self.width - 33, globe.y)
        anchors["globe"] = globe
        anchors["rest"] = CGPoint(x: 150, y: top + 262)
        if frame.menu { drawMenu(picked: frame.menuPicked) }
    }

    private func drawField(_ frame: DemoFrame) {
        let field = box(CGRect(x: 10, y: 10, width: Self.width - 20, height: 46), palette.chipBackground, radius: 10)
        let caret = UIView(frame: CGRect(x: 12, y: 12, width: 2, height: 22))
        caret.backgroundColor = palette.brandBlue
        field.addSubview(caret)
        guard !frame.field.isEmpty else {
            let hint = text("Message", 18, palette.muted)
            hint.frame.origin = CGPoint(x: 19, y: (46 - hint.bounds.height) / 2)
            field.addSubview(hint)
            return
        }
        let string = NSMutableAttributedString(string: frame.field, attributes: [.font: UIFont.systemFont(ofSize: 18), .foregroundColor: palette.ink])
        if let typing = frame.typing, let range = frame.field.range(of: typing, options: .backwards) {
            string.addAttributes([.underlineStyle: NSUnderlineStyle.single.rawValue, .underlineColor: SetupStyle.ring], range: NSRange(range, in: frame.field))
        }
        let label = UILabel()
        label.attributedText = string
        label.sizeToFit()
        label.frame.origin = CGPoint(x: 12, y: (46 - label.bounds.height) / 2)
        field.addSubview(label)
        caret.frame.origin.x = label.frame.maxX + 1
    }

    private func drawKeys(_ frame: DemoFrame) {
        func key(_ face: UIView?, _ x: CGFloat, _ row: Int, _ width: CGFloat, quiet: Bool = false, hit: Bool = false) -> UIView {
            let view = box(CGRect(x: x, y: top + 48 + CGFloat(row) * 50, width: width, height: 42), hit ? muted : quiet ? quietKey : keyColor, radius: 6)
            if let face { put(face, at: width / 2, 21, in: view) }
            return view
        }
        for (row, (letters, start)) in [("qwertyuiop", 3.5), ("asdfghjkl", 21.5), ("zxcvbnm", 57.5)].enumerated() {
            for (column, letter) in letters.enumerated() {
                let hit = frame.hitKey == letter
                _ = key(text(String(letter), 20, hit ? palette.onAccent : palette.ink), CGFloat(start) + CGFloat(column) * 36, row, 31, hit: hit)
            }
        }
        _ = key(symbol("shift", 15), 5.5, 2, 44, quiet: true)
        _ = key(symbol("delete.left", 15), 312.5, 2, 44, quiet: true)
        if frame.keyboard == .system {
            _ = key(text("123", 15), 5.5, 3, 80, quiet: true)
            _ = key(nil, 90.5, 3, 181)
            _ = key(text("return", 15), 276.5, 3, 80, quiet: true)
        } else {
            _ = key(text("123", 15), 5.5, 3, 52, quiet: true)
            _ = key(symbol("face.smiling", 16), 62.5, 3, 44, quiet: true)
            let space = key(nil, 111.5, 3, 160, hit: frame.hitKey == " ")
            let mode = text(frame.mode.short, 10, palette.muted)
            mode.frame.origin = CGPoint(x: 160 - mode.bounds.width - 6, y: 42 - mode.bounds.height - 3)
            space.addSubview(mode)
            _ = key(text("return", 15), 276.5, 3, 80, quiet: true)
        }
    }

    /// The strip above the keys: Apple's three words, NepType's mode name, or its suggestions.
    private func drawBar(_ frame: DemoFrame) {
        let middle = top + 20
        func divider(_ x: CGFloat) { box(CGRect(x: x, y: middle - 10, width: 1, height: 20), chip) }
        if frame.keyboard == .system {
            for (index, word) in ["I", "The", "I’m"].enumerated() {
                put(text(word, 15, muted), at: Self.width / 6 * CGFloat(index * 2 + 1), middle)
                if index > 0 { divider(Self.width / 3 * CGFloat(index)) }
            }
        } else if let suggestions = frame.suggestions {
            let cell = (Self.width - 44) / CGFloat(suggestions.count)
            for (index, word) in suggestions.enumerated() {
                let chosen = index == frame.chosen
                put(text(word, 16, chosen ? palette.brandBlue : palette.ink, weight: chosen ? .semibold : .regular), at: cell * (CGFloat(index) + 0.5), middle)
                if index > 0 { divider(cell * CGFloat(index)) }
            }
            let more = CGRect(x: Self.width - 44, y: top + 5, width: 34, height: 30)
            if frame.pulse > 0 {
                if frame.pulse == 2 { box(more.insetBy(dx: -7, dy: -7), SetupStyle.ring.withAlphaComponent(0.28), radius: 17) }
                ring(box(more, tint, radius: 10))
            } else {
                divider(Self.width - 44)
            }
            put(symbol("chevron.down", 13, palette.ink), at: more.midX, more.midY)
            anchors["more"] = touch(more)
        } else {
            let name = text(frame.mode.name + " ⇄", 15, frame.modePressed ? palette.ink : muted)
            let pill = CGRect(x: (Self.width - name.bounds.width) / 2 - 10, y: middle - 14, width: name.bounds.width + 20, height: 28)
            if frame.modePressed { box(pill, palette.segmentedActive, radius: 8) }
            put(name, at: Self.width / 2, middle)
            put(symbol("gearshape", 16, muted), at: Self.width - 24, middle)
            anchors["mode"] = touch(pill)
        }
    }

    /// Word chips, wrapped onto as many lines as they need. Returns the bottom edge.
    @discardableResult
    private func drawChips(_ words: [String], picked: String?, from y: CGFloat, inset: CGFloat) -> CGFloat {
        var x = inset, line = y
        for word in words {
            let pickedWord = word == picked
            let label = text(word, word.count > 6 ? 15 : 18, pickedWord ? palette.onAccent : palette.ink)
            let width = label.bounds.width + 28
            if x + width > Self.width - inset, x > inset { x = inset; line += 48 }
            let frame = CGRect(x: x, y: line, width: width, height: 40)
            let chip = box(frame, pickedWord ? palette.brandBlue : chip, radius: 9)
            put(label, at: width / 2, 20, in: chip)
            anchors["word:" + word] = touch(frame)
            x += width + 8
        }
        return line + 40
    }

    /// Every suggestion for the word, opened over the keys, with the report row last.
    private func drawList(_ words: [String], _ frame: DemoFrame) {
        drawChips(words, picked: frame.listPicked, from: top + 50, inset: 10)
        var row = CGRect(x: 0, y: top + 196, width: Self.width, height: 44)
        if frame.reportRowBoxed {
            row = CGRect(x: 6, y: top + 197, width: Self.width - 12, height: 40)
            ring(box(row, tint, radius: 10))
        } else {
            box(CGRect(x: 0, y: row.minY, width: Self.width, height: 1), chip)
        }
        let flag = symbol("flag", 13)
        let title = text("Wrong word? Tell us", 15)
        let nepali = text("शब्द मिलेन?", 15, muted)
        put(flag, at: row.minX + 12 + flag.bounds.width / 2, row.midY)
        put(title, at: row.minX + 34 + title.bounds.width / 2, row.midY)
        put(nepali, at: row.minX + 52 + title.bounds.width + nepali.bounds.width / 2, row.midY)
        anchors["reportRow"] = CGPoint(x: row.minX + 60, y: row.minY + row.height * 0.72)
    }

    /// The keyboard's own report panel, with its real wording.
    private func drawReport(_ report: DemoFrame.Report, typed: String) {
        let button = CGRect(x: 12, y: top + 188, width: Self.width - 24, height: 44)
        put(symbol("xmark", 13), at: Self.width - 22, top + 20)
        if report.thanks {
            put(text("धन्यवाद!", 22, weight: .semibold), at: Self.width / 2, top + 88)
            put(text("Open NepType to check it and send it.", 14, muted), at: Self.width / 2, top + 122)
            put(text("Done", 16, palette.onAccent, weight: .semibold), at: button.width / 2, 22, in: box(button, palette.accent, radius: 10))
            return
        }
        let title = text("Wrong word?", 17, weight: .semibold)
        put(title, at: 12 + title.bounds.width / 2, top + 20)
        let question = NSMutableAttributedString(string: "You typed \(typed) and got \(report.gave). What should it be?",
                                                 attributes: [.font: UIFont.systemFont(ofSize: 15), .foregroundColor: muted])
        for word in [typed, report.gave] {
            question.addAttributes([.foregroundColor: palette.ink, .font: UIFont.systemFont(ofSize: 15, weight: .semibold)],
                                   range: (question.string as NSString).range(of: word))
        }
        let asks = UILabel(frame: CGRect(x: 12, y: top + 40, width: Self.width - 24, height: 22))
        asks.attributedText = question
        asks.adjustsFontSizeToFitWidth = true
        scene.addSubview(asks)
        drawChips(report.chips, picked: report.picked, from: top + 72, inset: 12)
        let note = text("Nothing is sent from here. You send it in NepType.", 12, muted)
        put(note, at: 12 + note.bounds.width / 2, top + 174)
        put(text("Save report", 16, palette.onAccent, weight: .semibold), at: button.width / 2, 22, in: box(button, palette.accent, radius: 10))
        anchors["send"] = touch(button)
    }

    /// The list iOS opens when the globe key is held.
    private func drawMenu(picked: Bool) {
        let menu = box(CGRect(x: 12, y: top + 86, width: 210, height: 144), palette.surface, radius: 14)
        menu.clipsToBounds = true
        let rows: [(String, CGFloat, CGFloat)] = [("Keyboard Settings…", 0, 30), ("English (US)", 30, 38), ("Emoji", 68, 38), ("NepType", 106, 38)]
        for (index, (title, y, height)) in rows.enumerated() {
            if index == 3, picked { box(CGRect(x: 0, y: y, width: 210, height: height), SetupStyle.blue, in: menu) }
            if index > 0 { box(CGRect(x: 0, y: y, width: 210, height: 0.5), palette.line, in: menu) }
            let pickedRow = index == 3 && picked
            let label = index == 0 ? text(title, 12, muted) : text(title, 16, pickedRow ? palette.onAccent : palette.ink)
            put(label, at: 14 + label.bounds.width / 2, y + height / 2, in: menu)
            if index == 1, !picked { put(symbol("checkmark", 12), at: 190, y + height / 2, in: menu) }
        }
        anchors["menu"] = CGPoint(x: 78, y: top + 86 + 125)
    }
}

/// A recording of iOS Settings, made in the simulator: Keyboards, Allow Full Access, Allow.
/// With Reduce Motion on it shows one frame and does not move.
final class SettingsRecordingView: UIImageView {
    private static let file = Bundle.main.url(forResource: "HapticsDemo", withExtension: "gif")
    /// Allow Full Access with the ring around it.
    private static let still = 60
    private let reduceMotion: () -> Bool
    private var run = 0

    init(reduceMotion: @escaping () -> Bool = { UIAccessibility.isReduceMotionEnabled }) {
        self.reduceMotion = reduceMotion
        super.init(frame: .zero)
        contentMode = .scaleAspectFit
        backgroundColor = .black
        layer.cornerRadius = 16
        layer.cornerCurve = .continuous
        clipsToBounds = true
        isAccessibilityElement = true
        accessibilityTraits = .image
        accessibilityLabel = "In Settings, tap Keyboards, turn on Allow Full Access, then tap Allow."
        showStill()
        if let size = image?.size, size.width > 0 {
            heightAnchor.constraint(equalTo: widthAnchor, multiplier: size.height / size.width).isActive = true
        }
        NotificationCenter.default.addObserver(self, selector: #selector(restart), name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        restart()
    }

    @objc private func restart() {
        run += 1
        guard window != nil, !reduceMotion(), let file = Self.file else { showStill(); return }
        let current = run
        CGAnimateImageAtURLWithBlock(file as CFURL, nil) { [weak self] _, frame, stop in
            guard let self, self.run == current else { stop.pointee = true; return }
            self.image = UIImage(cgImage: frame)
        }
    }
    private func showStill() {
        guard let file = Self.file, let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let frame = CGImageSourceCreateImageAtIndex(source, Self.still, nil) else { return }
        image = UIImage(cgImage: frame)
    }
}
