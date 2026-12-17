#pragma once
#include "candidate_adapter.h"
#include <algorithm>
#include <functional>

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
    bool replaced_space = false;
    const std::u16string& mark() const { return marks[written]; }
    // What was typed: the full stop, and the space the mark took the place of.
    std::u16string typed() const { return replaced_space ? u" ." : u"."; }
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
    void reset() { corrected_.reset(); next_.reset(); joined_.clear(); selected_ = 0; }
    bool refresh(int mode) {
        selected_ = 0;
        auto query = adapter_.query();
        if (!query) return true;
        try {
            joined_.clear();
            auto ranked = corrected_ && !corrected_->roman_text() ? continue_(*corrected_, query->original, mode) : convert_(query->original, mode);
            if (next_ && !ranked.empty()) {
                auto whole = next_->roman;
                whole.insert(0, query->original);
                const auto values = next_->roman_text() ? convert_(whole, mode) : continue_(*next_, whole, mode);
                if (!values.empty() && values.front() != query->original && std::find(ranked.begin(), ranked.end(), values.front()) == ranked.end()) {
                    joined_ = values.front();
                    ranked.insert(ranked.begin() + 1, joined_);
                }
            }
            if (!adapter_.accept(*query, ranked)) return adapter_.accept(*query, {});
            auto choices = adapter_.candidates();
            if (!ranked.empty()) {
                auto found = std::find(choices.begin(), choices.end(), ranked.front());
                if (found != choices.end()) selected_ = static_cast<std::size_t>(found - choices.begin());
            }
            return true;
        } catch (...) {
            // Conversion failure keeps the exact Roman token as the only choice.
            return adapter_.accept(*query, {});
        }
    }
    Intent commit(bool space = false, bool forward = false, bool literal = false) {
        return adapter_.choose(literal ? 0 : selected_, space ? u" " : u"", forward);
    }
    Intent choose(std::size_t index, bool space = false, bool forward = false) {
        return adapter_.choose(index, space ? u" " : u"", forward);
    }
    void cycle(int direction) {
        const auto count = adapter_.candidates().size();
        if (count) selected_ = (selected_ + count + direction) % count;
    }
    std::size_t selected() const { return selected_; }
private:
    CandidateAdapter& adapter_;
    Convert convert_;
    Continue continue_;
    std::optional<TouchedWord> corrected_, next_;
    std::u16string joined_;
    std::size_t selected_ = 0;
};
}
