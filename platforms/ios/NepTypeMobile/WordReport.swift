import SwiftUI

/// What the pad knows about the word at the cursor when someone taps "Wrong word?".
struct WordReport: Equatable {
    var typed = ""
    var gave = ""
    var choices: [String] = []
    /// Offered on the form, but left out until the person adds it.
    var sentence = ""
    var mode = ""

    /// The sentence around a word, so a long draft is never offered whole. Empty when it is too long to send.
    static func sentence(in text: String, around word: NSRange) -> String {
        let source = text as NSString
        let end = try! NSRegularExpression(pattern: "[।?!\\n]|\\.(?=\\s|$)")
        let before = NSRange(location: 0, length: word.location)
        let from = end.matches(in: text, range: before).last.map { NSMaxRange($0.range) } ?? 0
        let after = NSRange(location: NSMaxRange(word), length: source.length - NSMaxRange(word))
        let to = end.firstMatch(in: text, range: after)?.range.location ?? source.length
        let sentence = source.substring(with: NSRange(location: from, length: max(0, to - from))).trimmingCharacters(in: .whitespacesAndNewlines)
        return sentence.unicodeScalars.count <= 300 ? sentence : ""
    }
}

/// Nothing leaves the phone until `submit`, and then only what the form shows.
@MainActor final class WordReportModel: ObservableObject {
    enum Kind: String { case word, other }
    enum Stage: Equatable { case editing, sending, sent, failed, busy }
    typealias Sender = (URLRequest) async throws -> Int

    let report: WordReport
    let choices: [String]
    let version: String
    /// The word list that gave the word. Nil when a keyboard saved the report without one.
    let words: Int?
    @Published var kind = Kind.word
    @Published var typed: String
    @Published var gave: String
    @Published var expected = ""
    /// "None of these" was chosen, so the right word is typed.
    @Published var typesExpected: Bool
    @Published var sentence = ""
    @Published var addsSentence = false
    @Published var comment = ""
    @Published private(set) var stage = Stage.editing
    private let sender: Sender

    init(_ report: WordReport, version: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
         words: Int? = EngineWords.revision, sender: @escaping Sender = WordReportModel.post) {
        self.report = report
        self.version = version
        self.words = words
        self.sender = sender
        var seen = Set([report.typed, report.gave, ""])
        choices = Array(report.choices.filter { seen.insert($0).inserted }.prefix(5))
        typed = report.typed
        gave = report.gave
        typesExpected = choices.isEmpty
    }

    var canSend: Bool {
        stage != .sending && !(kind == .word ? typed : comment).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Tapping the chosen word again clears it: an answer is never required.
    func pick(_ choice: String) {
        expected = !typesExpected && expected == choice ? "" : choice
        typesExpected = false
    }
    func pickNone() {
        typesExpected.toggle()
        expected = ""
    }

    var body: [String: Any] {
        var body: [String: Any] = ["kind": kind.rawValue, "platform": "ios", "version": version]
        if let words { body["words"] = words }
        if !report.mode.isEmpty { body["mode"] = report.mode }
        var fields = ["comment": (comment, 1000)]
        if kind == .word {
            fields["typed"] = (typed, 64)
            fields["gave"] = (gave, 64)
            fields["expected"] = (expected, 64)
            if addsSentence { fields["sentence"] = (sentence, 300) }
        }
        for (name, (value, limit)) in fields {
            let value = String(String.UnicodeScalarView(value.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.prefix(limit)))
            if !value.isEmpty { body[name] = value }
        }
        return body
    }

    func submit() async {
        guard canSend else { return }
        stage = .sending
        let status = (try? await sender(Self.request(body))) ?? 0
        stage = status == 200 ? .sent : status == 429 ? .busy : .failed
    }

    private static func request(_ body: [String: Any]) -> URLRequest {
        var request = URLRequest(url: URL(string: "https://neptype.com/api/report")!, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        return request
    }

    /// No cookies, cache or saved logins, so a report carries nothing the form does not show.
    nonisolated static func post(_ request: URLRequest) async throws -> Int {
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        return (try await session.data(for: request).1 as? HTTPURLResponse)?.statusCode ?? 0
    }
}

extension WordReportModel {
    /// A report saved in the keyboard, which never goes online, opened in the form as it was
    /// left there: the same words, the same choices and the right word picked. Its version and word
    /// list are the keyboard's too, which may be older than the app's. Nothing is sent until the
    /// form's Send report.
    convenience init(saved: [String: String], sender: @escaping Sender = WordReportModel.post) {
        let choices = (saved["choices"] ?? "").split(separator: "\n").map(String.init)
        self.init(WordReport(typed: saved["typed"] ?? "", gave: saved["gave"] ?? "", choices: choices, mode: saved["mode"] ?? ""),
                  version: saved["version"] ?? "", words: saved["words"].flatMap { Int($0) }, sender: sender)
        if let picked = saved["expected"], !picked.isEmpty {
            if self.choices.contains(picked) { pick(picked) } else { typesExpected = true; expected = picked }
        } else if saved["comment"] == "None of the suggestions" {
            typesExpected = true
        }
    }
}

struct WordReportForm: View {
    @ObservedObject var model: WordReportModel
    let close: () -> Void
    @FocusState private var focus: Field?
    private enum Field { case typed, expected, sentence, comment }

    private let ink = Color(Graphite.ink), muted = Color(Graphite.muted), line = Color(Graphite.line)
    private let surface = Color(Graphite.surface), accent = Color(Graphite.accent), onAccent = Color(Graphite.onAccent)

    var body: some View {
        ScrollView {
            Group { if model.stage == .sent { thanks } else { form } }
                .frame(maxWidth: 440).padding(20).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color(Graphite.background).ignoresSafeArea())
        .foregroundStyle(ink).tint(accent).preferredColorScheme(.dark)
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                (Text(model.kind == .word ? "Wrong word? " : "Report a problem ").font(.title2.bold())
                 + Text(model.kind == .word ? "शब्द मिलेन?" : "").font(.title3).foregroundColor(muted))
                    .accessibilityAddTraits(.isHeader)
                Text(model.kind == .word ? "Help us improve NepType. Tell us what it got wrong." : "Tell us what went wrong with NepType.")
                    .font(.subheadline).foregroundStyle(muted)
            }
            if model.kind == .word {
                if model.report.typed.isEmpty { unknownWord } else { knownWord }
                expected
                if !model.report.sentence.isEmpty { sentence }
            }
            VStack(alignment: .leading, spacing: 8) {
                model.kind == .word ? heading("Anything else?", optional: true) : heading("What happened?")
                box("Tell us more, in Nepali or English", $model.comment, .comment, lines: model.kind == .word ? 2 : 4)
            }
            Text("Only what you see here is sent, \(details). No name, no account.")
                .font(.caption).foregroundStyle(muted)
            if model.stage == .failed || model.stage == .busy {
                Text(model.stage == .busy ? "Too many reports at once. Try again in a minute." : "Your report was not sent. Check your connection and try again.")
                    .font(.subheadline).foregroundStyle(Color(SetupStyle.warning)).accessibilityIdentifier("report-error")
            }
            HStack(spacing: 10) {
                Button("Cancel", action: close).buttonStyle(Plate(fill: .clear, stroke: line, text: ink))
                Button { focus = nil; Task { await model.submit() } } label: {
                    Text(model.stage == .sending ? "Sending…" : "Send report").fontWeight(.semibold).frame(maxWidth: .infinity)
                }
                .buttonStyle(Plate(fill: accent, stroke: .clear, text: onAccent))
                .disabled(!model.canSend).opacity(model.canSend ? 1 : 0.45)
                .accessibilityIdentifier("report-send")
            }
            Button { focus = nil; model.kind = model.kind == .word ? .other : .word } label: {
                Text(model.kind == .word ? "Not about a word? Report another problem" : "Report a wrong word instead")
                    .font(.subheadline).underline().frame(maxWidth: .infinity, minHeight: 44)
            }
        }
        .disabled(model.stage == .sending)
    }

    var details: String {
        let mode = ["mixed": "Nepali + EN", "all": "All Nepali"][model.report.mode]
        let list = model.words.map { "word list \($0)" }
        return "with your app version\(list == nil ? "" : " and word list number") ("
            + [DeviceCopy.name, model.version, list, mode].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ") + ")"
    }

    private var knownWord: some View {
        HStack(spacing: 0) {
            ForEach([("You typed", model.typed), ("NepType gave", model.gave.isEmpty ? "—" : model.gave)], id: \.0) { name, value in
                VStack(alignment: .leading, spacing: 4) {
                    Text(name).font(.caption).foregroundStyle(muted)
                    Text(value).font(.title3)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(14).accessibilityElement(children: .combine)
                if name == "You typed" { line.frame(width: 1) }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .background(surface).clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(line))
    }

    private var unknownWord: some View {
        VStack(alignment: .leading, spacing: 8) {
            heading("You typed")
            box("jharna", $model.typed, .typed)
            heading("NepType gave", optional: true).padding(.top, 6)
            box("झर्न", $model.gave, nil)
        }
    }

    private var expected: some View {
        VStack(alignment: .leading, spacing: 8) {
            heading("What should it be?", optional: true)
            if !model.choices.isEmpty {
                Wrap(spacing: 8) {
                    ForEach(model.choices, id: \.self) { choice in
                        chip(choice, on: !model.typesExpected && model.expected == choice) { model.pick(choice) }
                    }
                    chip("None of these", on: model.typesExpected) {
                        model.pickNone()
                        focus = model.typesExpected ? .expected : nil
                    }
                }
            }
            if model.typesExpected { box("Type the right word", $model.expected, .expected) }
        }
    }

    private var sentence: some View {
        Group {
            if model.addsSentence {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        heading("Your sentence")
                        Spacer()
                        Button { model.addsSentence = false } label: { Label("Remove", systemImage: "xmark").font(.subheadline).frame(minHeight: 44) }
                    }
                    box("", $model.sentence, .sentence, lines: 2)
                }
            } else {
                Button { model.sentence = model.report.sentence; model.addsSentence = true } label: {
                    Label("Add the sentence I was typing", systemImage: "plus").font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).padding(.horizontal, 14)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(line, style: StrokeStyle(lineWidth: 1, dash: [4])))
                        .contentShape(Rectangle())
                }
            }
        }
    }

    private var thanks: some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.circle").font(.largeTitle).foregroundStyle(Color(SetupStyle.success)).accessibilityHidden(true)
            Text("धन्यवाद!").font(.title.bold())
            Text("Thank you. We got your report.").foregroundStyle(muted)
            Button("Done", action: close).buttonStyle(Plate(fill: accent, stroke: .clear, text: onAccent)).padding(.top, 8)
        }
        .padding(.top, 80)
    }

    private func heading(_ text: String, optional: Bool = false) -> some View {
        Text(text).font(.subheadline.weight(.semibold)) + Text(optional ? " Optional" : "").font(.subheadline).foregroundColor(muted)
    }

    private func box(_ hint: String, _ text: Binding<String>, _ field: Field?, lines: Int = 1) -> some View {
        TextField("", text: text, prompt: Text(hint).foregroundColor(muted.opacity(0.7)), axis: lines > 1 ? .vertical : .horizontal)
            .lineLimit(lines...max(lines, 6))
            .textInputAutocapitalization(.never).autocorrectionDisabled()
            .focused($focus, equals: field)
            .padding(12).frame(minHeight: 46)
            .background(Color(Graphite.background)).clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(line))
            .accessibilityLabel(hint)
    }

    private func chip(_ text: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(text, action: action).buttonStyle(Plate(fill: on ? accent : surface, stroke: on ? .clear : line, text: on ? onAccent : ink))
            .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct Plate: ButtonStyle {
    let fill: Color, stroke: Color, text: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.foregroundStyle(text).padding(.horizontal, 16).frame(minHeight: 44)
            .background(fill).clipShape(RoundedRectangle(cornerRadius: 11))
            .overlay(RoundedRectangle(cornerRadius: 11).stroke(stroke))
            .contentShape(Rectangle()).opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// Lays buttons out like words: the next one moves to a new line when it does not fit.
private struct Wrap: Layout {
    let spacing: CGFloat
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = place(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: proposal.width ?? frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, place(subviews, width: bounds.width)) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }
    private func place(_ subviews: Subviews, width: CGFloat) -> [CGRect] {
        var x: CGFloat = 0, y: CGFloat = 0, tallest: CGFloat = 0
        return subviews.map { view in
            let size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0, x + size.width > width { x = 0; y += tallest + spacing; tallest = 0 }
            defer { x += size.width + spacing; tallest = max(tallest, size.height) }
            return CGRect(origin: CGPoint(x: x, y: y), size: size)
        }
    }
}
