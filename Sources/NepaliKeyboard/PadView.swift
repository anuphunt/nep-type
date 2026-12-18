import Foundation
import NepaliCore

/// The suggestions for the word at the caret. Finding them can take a while, so it needs no view.
struct PadSuggestions: Sendable {
    let context: ContextChoice?
    let all: [String]
    let experimental: Set<String>
    let aksharantar: Set<String>
    let automaticAksharantar: Bool

    init?(_ composer: Composer, source: String, word: WordToken) {
        let engine = composer.engine, language = composer.state.language
        guard language != .english else { return nil }
        let candidates = engine.candidates(for: word.text)
        context = engine.contextChoices(in: source, language: language).first { $0.token == word }
        all = composer.orderedCandidates(context.map { engine.contextualCandidates(for: $0) } ?? candidates, for: word.text)
        experimental = Set(engine.typoCandidates(for: word.text))
        aksharantar = Set(engine.dictionaryCandidates(for: word.text))
        automaticAksharantar = engine.usesAksharantarAsDefault(for: word.text) && context?.preferred == candidates.first
    }
}

/// What the typing pad shows for one text and caret.
struct PadView: Sendable {
    let rendered: RenderedText
    let active: WordToken?
    let suggestions: PadSuggestions?

    init(_ composer: Composer, source: String, caret: Int) {
        rendered = composer.renderedText
        active = composer.engine.activeToken(in: source, caret: caret)
        suggestions = active.flatMap { PadSuggestions(composer, source: source, word: $0) }
    }
}
