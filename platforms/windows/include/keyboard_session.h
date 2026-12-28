#pragma once
#include "candidate_adapter.h"
#include <algorithm>
#include <functional>
#include <optional>

namespace neptype {
// A finished word around the caret, its Roman spelling and how many of those
// letters follow the caret. Not editable inside emails, links and code.
struct TouchedWord {
    std::u16string before, after, roman;
    std::size_t tail = 0;
    bool editable = false;
    bool roman_text() const { return before + after == roman; }
};
// A full stop written after a finished word. । and . are both offered until the
// next key; the keys to choose are the ones that choose a word.
struct StopChoice {
    std::vector<std::u16string> marks; // the one written first, then the other
    std::size_t written = 0;
    std::u16string space; // the space it took the place of: a no-break space in web editors
    const std::u16string& mark() const { return marks[written]; }
    // What was typed: the full stop, and the space the mark took the place of.
    std::u16string typed() const { return space + u"."; }
    // Whether the text before the caret still ends with the whole mark.
    bool ends(const std::u16string& before) const {
        return before.size() >= mark().size() && before.compare(before.size() - mark().size(), mark().size(), mark()) == 0;
    }
    // The marks as shown: । without the no-break space "Space before ।" writes with it.
    std::vector<std::u16string> labels() const {
        auto shown = marks;
        for (auto& label : shown) if (!label.empty() && label.front() == u'\u00a0') label.erase(0, 1);
        return shown;
    }
};
// A mark typed right after a finished word takes the place of its space.
inline bool takes_space(char16_t text) {
    return text == u'.' || text == u',' || text == u'?' || text == u'!' || text == u';' || text == u':' || text == u')' || text == u'\u0964';
}
// The mark that takes the place of the space a pick added, or nothing.
inline std::optional<std::u16string> mark_after_space(bool automatic, char16_t text) {
    if (!automatic || !takes_space(text)) return std::nullopt;
    return std::u16string(1, text);
}
// Punctuation that finishes a picked word and follows it.
inline bool finishes_pick(char16_t text) { return takes_space(text) && text != u'\u0964'; }
// A pick writes its space only where the word ends the line, like the shared
// engine. Mid-line the space already there stays the only one.
inline bool pick_writes_space(bool text_follows) { return !text_follows; }
// A plain Space right after a pick is the space the pick already wrote.
// Ctrl+Space and other shortcuts still do what they always do.
inline bool space_already_written(bool automatic, bool space_key, bool shortcut) {
    return automatic && space_key && !shortcut;
}
// After an edit the app did not accept, the rest of that word goes in as typed.
// NepType takes up typing again at the next key that does not type a letter or
// digit (Space, Enter, punctuation, arrows, Backspace or a shortcut), so one
// failed word never switches it off for the whole document.
inline bool resumes_after_failure(char16_t text) {
    const bool letter = (text >= u'a' && text <= u'z') || (text >= u'A' && text <= u'Z');
    return !letter && !(text >= u'0' && text <= u'9');
}
// The text on both sides of the caret right after a pick wrote its space.
// The next key meets that space only while the caret and the text are as they
// were; after a click or another edit, a space before the caret is the user's own.
struct AutomaticSpace {
    std::u16string before, after;
    bool at(const std::u16string& now_before, const std::u16string& now_after) const {
        return !before.empty() && before.back() == u' ' && now_before == before && now_after == after;
    }
};
// The live TSF service and portable tests use the same transaction policy.
// Ranking belongs to the shared engine. No host text or clipboard is read here.
class KeyboardSession {
public:
    using Convert = std::function<std::vector<std::u16string>(const std::u16string&, int)>;
    using Continue = std::function<std::vector<std::u16string>(const TouchedWord&, const std::u16string&, int)>;
    KeyboardSession(CandidateAdapter& adapter, Convert convert, Continue continued = {})
        : adapter_(adapter), convert_(std::move(convert)), continue_(std::move(continued)) {}
    // A letter typed at the end or in the middle of a word corrects that word.
    Intent correct(const TouchedWord& word, char16_t letter) {
        auto intent = adapter_.composition().resume(word.roman, word.tail, letter);
        if (intent.kind == Kind::Mark) corrected_ = word;
        return intent;
    }
    // Letters typed right before a word may be a new word or the start of that
    // one. The new word stays first; both read as one is the next choice.
    void join(const TouchedWord& next) { next_ = next; }
    // The word after the caret to replace too, when choosing this reads both as one.
    std::optional<std::u16string> joins(std::size_t index) const {
        const auto values = adapter_.candidates();
        if (!next_ || joined_.empty() || index >= values.size() || values[index] != joined_) return std::nullopt;
        return next_->after;
    }
    void reset() { corrected_.reset(); next_.reset(); joined_.clear(); selected_ = default_ = 0; keep_typed_ = false; }
    // Whether another choice than the one Space writes by default was picked. The word as typed
    // and a choice that takes in the next word are not finished by punctuation.
    bool picked() const { return selected_ != default_ && selected_ != 0 && !joins(selected_); }
    // Call before a key changes the word. Typed letters picked as they are stay picked through
    // punctuation (google. or 10.); any other key starts the choice again.
    void before_key(char16_t text) {
        keep_typed_ = finishes_pick(text) && selected_ == 0 && default_ != 0;
        if (!keep_typed_) selected_ = default_;
    }
    // What the engine is asked for the word as it is now. It holds copies only, so `rank`
    // can work it out on another thread while typing goes on.
    struct Lookup {
        CandidateQuery query;
        int mode = 0;
        std::optional<TouchedWord> corrected, next;
    };
    struct Ranked {
        std::vector<std::u16string> values;
        std::u16string joined;
        bool failed = false;
    };
    // Nothing when no word is being typed.
    std::optional<Lookup> lookup(int mode) const {
        auto query = adapter_.query();
        if (!query) return std::nullopt;
        return Lookup{std::move(*query), mode, corrected_, next_};
    }
    // Reads nothing of a session. An engine failure is an answer too: only the Roman word.
    static Ranked rank(const Lookup& lookup, const Convert& convert, const Continue& continued) {
        Ranked result;
        try {
            const auto& original = lookup.query.original;
            result.values = lookup.corrected && !lookup.corrected->roman_text() ? continued(*lookup.corrected, original, lookup.mode) : convert(original, lookup.mode);
            if (lookup.next && !result.values.empty()) {
                auto whole = lookup.next->roman;
                whole.insert(0, original);
                const auto values = lookup.next->roman_text() ? convert(whole, lookup.mode) : continued(*lookup.next, whole, lookup.mode);
                if (!values.empty() && values.front() != original && std::find(result.values.begin(), result.values.end(), values.front()) == result.values.end()) {
                    result.joined = values.front();
                    result.values.insert(result.values.begin() + 1, result.joined);
                }
            }
        } catch (...) {
            result = Ranked{};
            result.failed = true;
        }
        return result;
    }
    // Takes the answer to `lookup`. False, with nothing changed, when the word has changed since.
    bool accept(const Lookup& lookup, const Ranked& ranked) {
        const auto now = adapter_.query();
        if (!now || now->session != lookup.query.session || now->generation != lookup.query.generation || now->original != lookup.query.original) return false;
        selected_ = default_ = 0;
        joined_ = ranked.failed ? std::u16string() : ranked.joined;
        // Conversion failure keeps the exact Roman token as the only choice.
        if (ranked.failed || !adapter_.accept(lookup.query, ranked.values)) return adapter_.accept(lookup.query, {});
        const auto choices = adapter_.candidates();
        if (!ranked.values.empty()) {
            auto found = std::find(choices.begin(), choices.end(), ranked.values.front());
            if (found != choices.end()) default_ = static_cast<std::size_t>(found - choices.begin());
            if (!keep_typed_) selected_ = default_;
        }
        return true;
    }
    // Esc keeps the Roman word, which needs no answer from the engine.
    bool accept_roman(const Lookup& lookup) { Ranked none; none.failed = true; return accept(lookup, none); }
    bool refresh(int mode) {
        selected_ = default_ = 0;
        const auto asked = lookup(mode);
        if (!asked) return true;
        return accept(*asked, rank(*asked, convert_, continue_));
    }
    Intent commit(bool space = false, bool forward = false, bool literal = false) {
        return adapter_.choose(literal ? adapter_.typed() : selected_, space ? u" " : u"", forward);
    }
    Intent choose(std::size_t index, bool space = false, bool forward = false) {
        return adapter_.choose(index, space ? u" " : u"", forward);
    }
    void cycle(int direction) {
        const auto count = adapter_.candidates().size();
        if (count) selected_ = (selected_ + count + direction) % count;
    }
    std::size_t selected() const { return selected_; }
    // The choice Space writes when the person picks nothing.
    std::size_t usual() const { return default_; }
    // Whether the word is one already in the text, taken up again.
    bool correcting() const { return corrected_.has_value(); }
private:
    CandidateAdapter& adapter_;
    Convert convert_;
    Continue continue_;
    std::optional<TouchedWord> corrected_, next_;
    std::u16string joined_;
    std::size_t selected_ = 0, default_ = 0; // default_: what Space writes without a pick
    bool keep_typed_ = false;
};
}
