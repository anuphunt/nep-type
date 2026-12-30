package app.neptype.keyboard.core

import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener

/** The three output modes, named as in the Swift adapters. */
enum class TypingLanguage(val raw: String, val mode: Int) {
    NEPALI("nepali", 0), ENGLISH("english", 1), ALL_NEPALI("allNepali", 2);

    companion object {
        fun ofMode(mode: Int) = when (mode) { 1 -> ENGLISH; 2 -> ALL_NEPALI; else -> NEPALI }
        fun ofRaw(raw: String?) = entries.firstOrNull { it.raw == raw }
    }
}

/** UTF-16 offsets, the same as Kotlin string indexes. */
data class WordToken(val text: String, val start: Int, val end: Int, val isLiteral: Boolean)
data class RenderedWord(val source: WordToken, val outputStart: Int, val outputEnd: Int)
data class RenderedText(val text: String, val words: List<RenderedWord>)
/** What a typed full stop is written as, and whether it takes the place of the space before it. */
data class FullStop(val mark: String, val replacesSpace: Boolean)
data class ContextChoice(val token: WordToken, val preferred: String, val uncertain: Boolean)
/**
 * Backtick parity for the current line, shared by composition sessions and English
 * autocorrection. Mirrors the engine's `LineState`: a known line/field start gives exact
 * parity; a clipped context seeds parity from the visible backticks instead of failing closed.
 */
data class LineState(val startKnown: Boolean = true, val inside: Boolean = false) {
    fun append(text: String): LineState {
        var known = startKnown
        var code = inside
        for (c in text) when (c) {
            '\n', '\r' -> { code = false; known = true }
            '`' -> code = !code
        }
        return LineState(known, code)
    }

    fun backspace(removed: Char?): LineState = when (removed) {
        '`' -> copy(inside = !inside)
        '\n', '\r' -> copy(startKnown = false)
        else -> this
    }

    companion object {
        fun seed(context: String, clippedBefore: Boolean): LineState {
            val line = context.split('\n', '\r').lastOrNull() ?: context
            val hasBreak = context.any { it == '\n' || it == '\r' }
            return LineState(startKnown = !clippedBefore || hasBreak, inside = line.count { it == '`' } % 2 == 1)
        }
    }
}

/**
 * The word right before the caret and up to three words to replace it with, best first.
 * [nepaliEnglish] is given in Nepali + EN only: the suggestions that belong in that mode's bar.
 */
data class EnglishWord(
    val word: String,
    val suggestions: List<String>,
    val correction: String? = null,
    val nepaliEnglish: List<String> = emptyList(),
)
/** One letter key's frame in the same coordinate space as a swipe path. */
data class SwipeKey(val letter: String, val x: Float, val y: Float, val width: Float, val height: Float)

/**
 * One word a swipe offers in Nepali + EN or All Nepali. [roman] is the Roman spelling it
 * belongs to; for a word in Roman letters, the text itself.
 */
data class SwipeChoice(val text: String, val roman: String)

/**
 * Pure JSON request/response codec for `englishSuggestions` and `lineState`.
 * Kept separate from the JNI transport so it can be tested on the JVM and shared by adapters.
 */
object EnglishSuggestionsJson {
    fun request(
        before: String,
        after: String,
        mode: Int = TypingLanguage.ENGLISH.mode,
        clippedBefore: Boolean = false,
        lineState: LineState? = null,
        written: String? = null,
        myWords: Map<String, String> = emptyMap(),
    ): Map<String, Any?> = buildMap {
        put("op", "englishSuggestions")
        put("before", before)
        put("after", after)
        put("mode", mode)
        put("clippedBefore", clippedBefore)
        if (lineState != null) put("lineState", lineStateJson(lineState))
        // The first choice of the caller's Nepali + EN session for the word; decides nepaliEnglish.
        if (written != null) put("written", written)
        if (myWords.isNotEmpty()) put("myWords", myWords)
    }

    fun requestJson(
        before: String,
        after: String,
        mode: Int = TypingLanguage.ENGLISH.mode,
        clippedBefore: Boolean = false,
        lineState: LineState? = null
    ): String = RustEngine.encode(request(before, after, mode, clippedBefore, lineState))

    fun parse(value: Any?): EnglishWord? {
        if (value == null) return null
        val map = RustEngine.obj(value)
        return EnglishWord(
            word = map["word"] as String,
            suggestions = RustEngine.strings(map["suggestions"]),
            correction = (map["correction"] as? String)?.takeIf { it.isNotEmpty() },
            nepaliEnglish = map["nepaliEnglish"]?.let { RustEngine.strings(it) } ?: emptyList(),
        )
    }

    fun decode(json: String): EnglishWord? = parse(RustEngine.decode(json))

    fun lineStateJson(state: LineState): Map<String, Any?> =
        mapOf("startKnown" to state.startKnown, "inside" to state.inside)

    fun parseLineState(value: Any?): LineState? {
        if (value == null) return null
        val map = RustEngine.obj(value)
        return LineState(
            startKnown = map["startKnown"] as? Boolean ?: true,
            inside = map["inside"] as? Boolean ?: false,
        )
    }

    fun lineStateRequest(action: String, before: String? = null, clippedBefore: Boolean = false,
                         state: LineState? = null, text: String? = null, removed: Char? = null): Map<String, Any?> =
        buildMap {
            put("op", "lineState")
            put("action", action)
            if (before != null) { put("before", before); put("clippedBefore", clippedBefore) }
            if (state != null) put("state", lineStateJson(state))
            if (text != null) put("text", text)
            if (removed != null) put("removed", removed.toString())
        }
}


/** Pure JSON payload/response adapter for swipe decoding, safe on malformed responses. */
object SwipeJson {
    fun keysPayload(keys: List<SwipeKey>): List<Map<String, Any?>> = keys.map {
        mapOf("letter" to it.letter, "x" to it.x.toDouble(), "y" to it.y.toDouble(), "width" to it.width.toDouble(), "height" to it.height.toDouble())
    }
    fun request(points: List<Pair<Float, Float>>, keys: List<SwipeKey>, letterCase: String): Map<String, Any?> = mapOf(
        "op" to "swipe",
        "points" to points.map { listOf(it.first.toDouble(), it.second.toDouble()) },
        "keys" to keysPayload(keys),
        "case" to letterCase,
    )
    /** A swipe in Nepali + EN or All Nepali, written from the session's [state]. */
    fun nepaliRequest(
        points: List<Pair<Float, Float>>, keys: List<SwipeKey>, letterCase: String,
        mode: Int, state: Any?, learned: Map<String, String>, myWords: Map<String, String>,
    ): Map<String, Any?> = request(points, keys, letterCase) + mapOf("mode" to mode, "state" to state, "learned" to learned, "myWords" to myWords)
    fun warmRequest(keys: List<SwipeKey>, mode: Int = TypingLanguage.ENGLISH.mode): Map<String, Any?> =
        mapOf("op" to "swipeWarm", "mode" to mode, "keys" to keysPayload(keys))
    fun parseChoices(value: Any?): List<SwipeChoice> = runCatching {
        RustEngine.list(RustEngine.obj(value)["choices"]).map {
            val choice = RustEngine.obj(it)
            SwipeChoice(choice["text"] as String, choice["roman"] as String)
        }
    }.getOrDefault(emptyList())
    fun decodeChoices(json: String): List<SwipeChoice> = runCatching { parseChoices(RustEngine.decode(json)) }.getOrDefault(emptyList())
    fun parse(value: Any?): List<String> = runCatching {
        val map = value as Map<*, *>
        val list = map["candidates"] as? List<*> ?: return emptyList()
        if (list.any { it !is String }) return emptyList()
        list.map { it as String }
    }.getOrDefault(emptyList())
    fun parseWarm(value: Any?): Boolean = runCatching {
        (value as? Map<*, *>)?.get("ready") as? Boolean ?: false
    }.getOrDefault(false)
    fun decode(json: String): List<String> = runCatching { parse(RustEngine.decode(json)) }.getOrDefault(emptyList())
    fun decodeWarm(json: String): Boolean = runCatching { parseWarm(RustEngine.decode(json)) }.getOrDefault(false)
}

/**
 * JSON transport to the shared Rust engine. Every language decision is made in
 * Rust; these adapters only convert values, exactly as the Swift ones do.
 */
object RustEngine {
    fun query(request: Map<String, Any?>): Any? =
        decode(SharedEngine.query(encode(request)) ?: error("The shared Rust engine rejected an adapter request"))

    fun composerQuery(handle: Long, request: Map<String, Any?>): Any? =
        decode(SharedEngine.composerQuery(handle, encode(request)) ?: error("The shared Rust engine rejected a composer request"))

    fun encode(value: Any?): String = when (value) {
        is Map<*, *>, is List<*> -> wrap(value).toString()
        else -> JSONObject.quote(value?.toString() ?: "")
    }
    fun decode(text: String): Any? = unwrap(JSONTokener(text).nextValue())

    private fun wrap(value: Any?): Any? = when (value) {
        null -> JSONObject.NULL
        is Map<*, *> -> JSONObject().also { json -> for ((k, v) in value) json.put(k.toString(), wrap(v)) }
        is List<*> -> JSONArray().also { json -> for (v in value) json.put(wrap(v)) }
        else -> value
    }
    private fun unwrap(value: Any?): Any? = when (value) {
        JSONObject.NULL -> null
        is JSONObject -> buildMap { for (k in value.keys()) put(k, unwrap(value.get(k))) }
        is JSONArray -> List(value.length()) { unwrap(value.get(it)) }
        else -> value
    }

    @Suppress("UNCHECKED_CAST")
    fun obj(value: Any?) = value as Map<String, Any?>
    @Suppress("UNCHECKED_CAST")
    fun list(value: Any?) = value as List<Any?>
    fun strings(value: Any?) = list(value).map { it as String }
    fun int(value: Any?) = (value as Number).toInt()

    fun token(value: Any?): WordToken {
        val map = obj(value)
        return WordToken(map["text"] as String, int(map["start"]), int(map["end"]), map["literal"] as Boolean)
    }
    fun token(value: WordToken): Map<String, Any?> =
        mapOf("text" to value.text, "start" to value.start, "end" to value.end, "literal" to value.isLiteral)

    fun rendered(value: Any?): RenderedText {
        val map = obj(value)
        val words = list(map["words"]).map {
            val word = obj(it)
            RenderedWord(token(word), int(word["outputStart"]), int(word["outputEnd"]))
        }
        return RenderedText(map["text"] as String, words)
    }
}

/** Stateless lookups. Kotlin adapter only. */
class Transliterator {
    private fun call(op: String, source: String, values: Map<String, Any?> = emptyMap()): Any? =
        RustEngine.query(values + mapOf("op" to op, "source" to source))

    fun tokens(source: String): List<WordToken> = RustEngine.list(call("tokens", source)).map(RustEngine::token)
    fun activeToken(source: String, caret: Int): WordToken? =
        tokens(source).firstOrNull { !it.isLiteral && caret >= it.start && caret <= it.end }
    fun candidates(input: String): List<String> = RustEngine.strings(call("candidates", input))
    /** Up to two whole Nepali words that start with the letters in [input], best first. */
    fun completions(input: String, language: TypingLanguage): List<String> =
        RustEngine.strings(call("completions", input, mapOf("mode" to language.mode)))
    /** The flag, animal or greeting [word], the word to be written, names; null for none. */
    fun emoji(word: String): String? = call("emoji", word) as? String
    /** Legacy caller: English mode (1), not clipped, no tracked line state. */
    fun englishSuggestions(before: String, after: String): EnglishWord? =
        englishSuggestions(before, after, TypingLanguage.ENGLISH.mode, false, null)

    /** Explicit mode (0 Nepali + EN, 1 English, 2 All Nepali), clipping and tracked line parity. */
    fun englishSuggestions(
        before: String,
        after: String,
        mode: Int,
        clippedBefore: Boolean = false,
        lineState: LineState? = null,
        written: String? = null,
    ): EnglishWord? = runCatching {
        EnglishSuggestionsJson.parse(RustEngine.query(
            EnglishSuggestionsJson.request(before, after, mode, clippedBefore, lineState, written, MyWords.current)))
    }.getOrNull()

    /** Typed-language overload for callers that keep a [TypingLanguage]. */
    fun englishSuggestions(
        before: String,
        after: String,
        mode: TypingLanguage,
        clippedBefore: Boolean = false,
        lineState: LineState? = null,
        written: String? = null,
    ): EnglishWord? = englishSuggestions(before, after, mode.mode, clippedBefore, lineState, written)

    /** Seed the engine's line parity from available context; clipped starts seed from visible backticks. */
    fun lineStateSeed(before: String, clippedBefore: Boolean = false): LineState {
        val result = RustEngine.query(EnglishSuggestionsJson.lineStateRequest("seed", before, clippedBefore))
        return EnglishSuggestionsJson.parseLineState(result) ?: LineState.seed(before, clippedBefore)
    }

    fun lineStateAppend(state: LineState, text: String): LineState {
        val result = RustEngine.query(EnglishSuggestionsJson.lineStateRequest("append", state = state, text = text))
        return EnglishSuggestionsJson.parseLineState(result) ?: state.append(text)
    }

    fun lineStateBackspace(state: LineState, removed: Char?): LineState {
        val result = RustEngine.query(EnglishSuggestionsJson.lineStateRequest("backspace", state = state, removed = removed))
        return EnglishSuggestionsJson.parseLineState(result) ?: state.backspace(removed)
    }

    fun lineStateReset(): LineState {
        val result = RustEngine.query(EnglishSuggestionsJson.lineStateRequest("reset"))
        return EnglishSuggestionsJson.parseLineState(result) ?: LineState()
    }
    /** Ranked English words for a swipe path over the given letter-key geometry. */
    fun swipe(points: List<Pair<Float, Float>>, keys: List<SwipeKey>, letterCase: String): List<String> =
        runCatching { SwipeJson.parse(RustEngine.query(SwipeJson.request(points, keys, letterCase))) }.getOrDefault(emptyList())

    /** Build the word lists of [mode] while idle so the first glide does not pay for them. */
    fun swipeWarm(keys: List<SwipeKey>, mode: TypingLanguage = TypingLanguage.ENGLISH): Boolean =
        runCatching { SwipeJson.parseWarm(RustEngine.query(SwipeJson.warmRequest(keys, mode.mode))) }.getOrDefault(false)

    fun contextChoices(source: String, language: TypingLanguage): List<ContextChoice> =
        RustEngine.list(call("context", source, mapOf("mode" to language.mode))).map {
            val map = RustEngine.obj(it)
            ContextChoice(RustEngine.token(map["token"]), map["preferred"] as String, map["uncertain"] as Boolean)
        }
    /** What a full stop typed after [text] becomes; null when it does not follow a Nepali word. */
    fun fullStop(text: String, language: TypingLanguage): FullStop? = stop("fullStop", text, language)
    /** What a double Space writes after [text] as the purnabiram; null when । goes in alone. */
    fun purnabiram(text: String, language: TypingLanguage): FullStop? = stop("purnabiram", text, language)
    private fun stop(op: String, text: String, language: TypingLanguage): FullStop? =
        call(op, text, mapOf("mode" to language.mode, "purnabiramSpace" to InputSession.purnabiramSpace))?.let {
            val map = RustEngine.obj(it)
            FullStop(map["mark"] as String, map["replacesSpace"] as Boolean)
        }
    /**
     * The purnabiram and the full stop, the written one first, when [text] ends with either after a Nepali word.
     * The purnabiram includes the space before it when "Space before ।" is on.
     */
    fun fullStopChoices(text: String, language: TypingLanguage): List<String> =
        RustEngine.strings(call("fullStopChoices", text, mapOf("mode" to language.mode, "purnabiramSpace" to InputSession.purnabiramSpace)))
    fun contextualCandidates(choice: ContextChoice): List<String> = RustEngine.strings(RustEngine.query(mapOf(
        "op" to "contextualCandidates",
        "choice" to mapOf("token" to RustEngine.token(choice.token), "preferred" to choice.preferred, "uncertain" to choice.uncertain)
    )))
}

data class CompositionSnapshot(
    val source: String = "",
    val language: TypingLanguage = TypingLanguage.NEPALI,
    val overrides: Map<Int, String> = emptyMap()
)

/**
 * The typing pad's document. Rust owns the text, choices and undo history.
 * Not thread safe: hand a [copy] to another thread.
 */
class Composer private constructor(private var handle: Long) : AutoCloseable {
    constructor() : this(SharedEngine.composerCreate())
    val engine = Transliterator()
    private var cached: Map<String, Any?>? = null

    init { check(handle != 0L) { "Shared engine unavailable" } }

    /** An independent document with the same text, choices and history. */
    fun copy(): Composer = Composer(SharedEngine.composerClone(handle)).also { it.cached = cached }

    private fun response(): Map<String, Any?> =
        cached ?: RustEngine.obj(RustEngine.composerQuery(handle, mapOf("op" to "composer"))).also { cached = it }
    private fun renderedResponse(): Map<String, Any?> {
        val current = response()
        if (current["rendered"] != null) return current
        return RustEngine.obj(RustEngine.composerQuery(handle, mapOf("op" to "composer"))).also { cached = it }
    }

    val state: CompositionSnapshot get() {
        val current = RustEngine.obj(RustEngine.obj(response()["state"])["current"])
        val overrides = RustEngine.obj(current["overrides"]).mapNotNull { (k, v) -> k.toIntOrNull()?.let { it to (v as String) } }.toMap()
        return CompositionSnapshot(current["source"] as String, TypingLanguage.ofMode(RustEngine.int(current["mode"])), overrides)
    }
    val renderedText: RenderedText get() = RustEngine.rendered(renderedResponse()["rendered"])
    val canUndo: Boolean get() = response()["canUndo"] as Boolean
    val canRedo: Boolean get() = response()["canRedo"] as Boolean

    private fun change(action: Map<String, Any?>) {
        cached = RustEngine.obj(RustEngine.composerQuery(handle, mapOf("op" to "composer", "actions" to listOf(action), "deferRender" to true)))
    }
    fun setSource(value: String) = change(mapOf("op" to "source", "text" to value))
    fun setLanguage(value: TypingLanguage) = change(mapOf("op" to "mode", "mode" to value.mode))
    fun choose(candidate: String, token: WordToken) = change(mapOf("op" to "choose", "token" to RustEngine.token(token), "value" to candidate))
    fun undo() = change(mapOf("op" to "undo"))
    fun redo() = change(mapOf("op" to "redo"))
    fun setPreferredSpellings(values: Map<String, String>) = change(mapOf("op" to "preferences", "values" to values))
    /** The person's own words, for words typed from now on. Those already in the text stay. */
    fun setMyWords(values: Map<String, String>) = change(mapOf("op" to "myWords", "values" to values))
    /**
     * The word at [caret] and its suggestions in the order to show them, with learned and saved
     * words in their places. Null where the caret touches no word that can be changed.
     */
    fun suggestions(caret: Int): Pair<WordToken, List<String>>? {
        val reply = RustEngine.obj(RustEngine.composerQuery(handle, mapOf("op" to "composer", "choicesFor" to caret, "deferRender" to true)))
        return reply["word"]?.let { RustEngine.token(it) to RustEngine.strings(reply["choices"]) }
    }
    /** Picks made earlier for the words of this text, by where each starts. */
    fun restoreChoices(choices: Map<Int, String>) {
        cached = RustEngine.obj(RustEngine.composerQuery(handle,
            mapOf("op" to "composer", "restoreChoices" to choices.mapKeys { it.key.toString() }, "deferRender" to true)))
    }

    @Synchronized override fun close() {
        if (handle != 0L) { SharedEngine.composerDestroy(handle); handle = 0 }
    }
    @Suppress("removal", "DEPRECATION")
    protected fun finalize() = close()
}

/**
 * The keyboard's word being typed. Rust owns composition and context; each
 * change crosses once and reads come from the cached reply.
 */
class InputSession {
    private var payload: Any? = emptyMap<String, Any?>()
    var roman = ""; private set
    var context: List<String> = emptyList(); private set
    var selection = 0; private set
    var language = TypingLanguage.NEPALI; private set
    var candidates: List<String> = emptyList(); private set
    var markedText = ""; private set
    var composingText = ""; private set
    /** Roman letters after the caret; zero unless a finished word was taken up again. */
    var tail = 0; private set
    /** True while the word continues a Nepali word that was already in the text. */
    var continuesNepali = false; private set
    val romanBeforeCaret get() = roman.dropLast(tail)
    val isComposing get() = roman.isNotEmpty()

    private fun change(action: Map<String, Any?>): Map<String, Any?> {
        val r = RustEngine.obj(RustEngine.query(mapOf("op" to "session", "state" to payload, "learned" to learned, "myWords" to MyWords.current, "purnabiramSpace" to purnabiramSpace, "actions" to listOf(action))))
        val state = RustEngine.obj(r["state"])
        payload = state
        roman = state["roman"] as String
        context = RustEngine.strings(state["context"])
        selection = RustEngine.int(state["selection"])
        tail = RustEngine.int(state["tail"])
        continuesNepali = state["original"] != null
        language = TypingLanguage.ofMode(RustEngine.int(state["mode"]))
        candidates = RustEngine.strings(r["candidates"])
        markedText = r["markedText"] as String
        composingText = r["composingText"] as String
        return RustEngine.obj(RustEngine.list(r["trace"]).first())
    }
    /** A copy that changes on its own, for going back to this point. */
    fun copy(): InputSession {
        val from = this
        return InputSession().apply {
            payload = from.payload; roman = from.roman; context = from.context; selection = from.selection; language = from.language
            candidates = from.candidates; markedText = from.markedText; composingText = from.composingText; tail = from.tail; continuesNepali = from.continuesNepali
        }
    }
    /** [enabled] is the saved choice; without one the typing mode decides. */
    fun digitKeys(before: String, clippedBefore: Boolean, enabled: Boolean?): String =
        RustEngine.query(mapOf("op" to "digitKeys", "state" to payload, "before" to before,
            "clippedBefore" to clippedBefore, "enabled" to enabled)) as String

    companion object {
        /**
         * The learned word that comes first for a Roman spelling ([LearnedChoices.preferences]),
         * for every session of this process: a copy kept for going back follows the words
         * learned since. Read on conversion threads, set on the main one.
         */
        @Volatile var learned: Map<String, String> = emptyMap()
        /** "Space before ।" ([KeyboardSettings.purnabiramSpace]), sent with each change like [learned]. */
        @Volatile var purnabiramSpace = false
        /** Whether 0–9 types Nepali digits in [language] before a choice is saved. */
        fun nepaliDigitsDefault(language: TypingLanguage) =
            RustEngine.query(mapOf("op" to "nepaliDigitsDefault", "mode" to language.mode)) as Boolean
    }

    fun append(text: String, localizeDigit: Boolean = false) =
        change(mapOf("op" to "append", "text" to text, "localizeDigit" to localizeDigit))["accepted"] as Boolean
    /**
     * Continues a word already in the text, with the caret between [before] and [after].
     * [typed] is the Roman typed for it, if known.
     */
    fun resume(before: String, after: String, typed: String = "") =
        change(mapOf("op" to "resume", "before" to before, "after" to after, "typed" to typed))["accepted"] as Boolean
    fun backspace() = change(mapOf("op" to "backspace"))["accepted"] as Boolean
    /** Suggestions for the word as it is, by the words learned and saved now. Call after [MyWords.current] changes. */
    fun refresh() { change(mapOf("op" to "cycle", "delta" to 0)) }
    fun select(value: String) = change(mapOf("op" to "select", "text" to value))["accepted"] as Boolean
    /** Accepts a tapped completion and keeps the sentence. False, with nothing changed, when it was not on offer. */
    fun complete(value: String) = change(mapOf("op" to "complete", "text" to value))["accepted"] as Boolean
    fun commit(keepContext: Boolean = false, keepLiteralState: Boolean = false) =
        change(mapOf("op" to "commit", "keepContext" to keepContext, "keepLiteralState" to keepLiteralState))["result"] as? String
    /**
     * What a swipe over the letter keys may mean here in Nepali + EN or All Nepali, the word to
     * write first. A word still being typed counts as the word before. Empty when nothing fits.
     */
    fun swipe(points: List<Pair<Float, Float>>, keys: List<SwipeKey>, letterCase: String): List<SwipeChoice> = runCatching {
        SwipeJson.parseChoices(RustEngine.query(SwipeJson.nepaliRequest(points, keys, letterCase, language.mode, payload, learned, MyWords.current)))
    }.getOrDefault(emptyList())
    /** Keeps the sentence after a swipe wrote [choice]. False, with nothing changed, while a word is typed. */
    fun swiped(choice: SwipeChoice) =
        change(mapOf("op" to "swiped", "text" to choice.text, "roman" to choice.roman))["accepted"] as Boolean
    fun cancel() = change(mapOf("op" to "cancel"))["result"] as? String
    fun reset() { change(mapOf("op" to "reset")) }
    fun setLanguage(value: TypingLanguage) { change(mapOf("op" to "setMode", "mode" to value.mode)) }
}

/**
 * The Roman or Nepali word the caret touches. Rust decides what belongs to it. [editable] is
 * false inside emails, links, paths and code, where letters go in as typed.
 */
data class TouchedWord(val before: String, val after: String, val editable: Boolean) {
    val text get() = before + after
    companion object {
        /** Null between words and in mixed-script words. */
        fun find(before: String, after: String): TouchedWord? {
            val r = RustEngine.query(mapOf("op" to "touchedWord", "before" to before, "after" to after)) ?: return null
            val map = RustEngine.obj(r)
            return TouchedWord(map["before"] as String, map["after"] as String, map["editable"] as Boolean)
        }
    }
}
