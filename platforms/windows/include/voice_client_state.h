#pragma once
// One app's side of a dictation, without Windows: which keys it takes, which phrases may be
// inserted and when the characters typed meanwhile go in. The text service carries it out.
#include "voice_protocol.h"
#include <deque>
#include <utility>
#include <vector>

namespace neptype::voice {
using Milliseconds = std::int64_t;

struct HeldKey {
    unsigned key = 0;        // the virtual key
    std::u16string text;     // the characters it gave when it was pressed
    bool direct = false;     // with AltGr or a dead key: written as it is, never part of a Roman word
};
enum class Note { none, unavailable, restart, stopped };
enum class Press { shortcut, escape, character, enter, backspace, choice, other };

class ClientState {
public:
    enum class Stage { idle, starting, asking, listening, finishing };
    static constexpr Milliseconds kAnswerLimit = 5000, kInsertLimit = 5000, kHeldLimit = 30000, kSilentHelperLimit = 60000;
    static constexpr std::size_t kHeldCount = 256;

    struct KeyResult {
        bool consumed = false;      // the app never gets this key
        bool start = false;         // begin a dictation: call begin()
        bool choose = false;        // the key acts on the transcript choice
        bool enter_held = false;    // enter take_held() before the key does anything
    };
    struct Phrase { std::uint32_t number = 0; std::string text; Milliseconds arrived = 0; };

    Stage stage() const { return stage_; }
    bool active() const { return stage_ != Stage::idle; }
    int mode() const { return mode_; }
    const Token& token() const { return token_; }
    // Messages for the helper, in order. The dictation's own connection carries them.
    std::vector<Message> take_messages() { return std::exchange(out_, {}); }
    Note take_note() { return std::exchange(note_, Note::none); }
    // The dictation is over and its connection can be closed.
    bool take_closed() { return std::exchange(closed_, false); }

    void begin(const Token& token, const Rect& caret, int mode, Milliseconds now) {
        reset(); token_ = token; mode_ = mode; since_ = heard_ = now; stage_ = Stage::starting;
        auto m = message(Type::start); m.avoid = caret; out_.push_back(m);
    }

    // `repeat`: the key is held down. `choice`: a transcript choice is on screen.
    KeyResult key(Press press, bool repeat, bool choice, HeldKey held = {}, Milliseconds now = 0) {
        KeyResult r;
        if (repeat && swallowed_ && *swallowed_ == press) { r.consumed = true; return r; }
        swallowed_.reset();
        const auto swallow = [&] { swallowed_ = press; r.consumed = true; };
        switch (stage_) {
        case Stage::idle:
            if (press == Press::shortcut) {
                if (repeat) return r; // held down where the app has it
                swallow(); r.start = true;
            }
            else if (choice && press == Press::choice) r.consumed = r.choose = true;
            else if (choice && press == Press::escape) swallow();
            return r;
        case Stage::starting: case Stage::asking:
            if (press == Press::shortcut) { swallow(); return r; }
            if (stage_ == Stage::asking && press == Press::enter) {
                auto m = message(Type::answer); m.yes = true; out_.push_back(m);
                swallow(); return r;
            }
            if (press == Press::escape) swallow();
            cancel(); return r;
        case Stage::listening:
            if (press == Press::choice && choice) { r.consumed = r.choose = true; return r; }
            if (press == Press::escape) { swallow(); cancel(); return r; }
            stop();
            if (press == Press::shortcut) swallow();
            else if (press == Press::character) hold(r, std::move(held), now);
            return r;
        case Stage::finishing:
            if (press == Press::shortcut) { swallow(); return r; }
            if (press == Press::escape) { swallow(); cancel(); return r; }
            if (press == Press::choice && choice && held_.empty()) { r.consumed = r.choose = true; return r; }
            if (press == Press::character) { hold(r, std::move(held), now); return r; }
            if (held_.empty()) return r;
            if (press == Press::backspace) { held_.pop_back(); r.consumed = true; return r; }
            end(); r.enter_held = true; return r;
        }
        return r;
    }

    // Nothing more is inserted by this dictation. Closing the pipe tells the helper, which turns
    // the microphone off and shows what is still to come. `moved`: the caret is no longer where the
    // dictation was started, so the held characters go in there as plain letters.
    void leave(bool moved) {
        if (stage_ == Stage::starting || stage_ == Stage::asking) { cancel(); return; }
        if (active()) { moved_ = moved && !held_.empty(); end(); }
    }
    // Escape, or a key while nothing is recorded yet.
    void cancel() {
        if (!active()) return;
        out_.push_back(message(Type::cancel)); end();
    }

    void received(const Message& m, Milliseconds now) {
        if (!active()) return;
        heard_ = now;
        if (m.type == Type::ready) return; // the helper answers `start` with a state
        if (m.token != token_) return;     // another dictation's
        if (m.type == Type::state) {
            switch (m.state) {
            case State::asking: if (stage_ == Stage::starting) stage_ = Stage::asking; break;
            case State::listening: if (stage_ == Stage::starting || stage_ == Stage::asking) stage_ = Stage::listening; break;
            case State::finishing: if (stage_ == Stage::listening) stage_ = Stage::finishing; break;
            case State::ended: case State::declined: ended_ = true; stage_ = Stage::finishing; settle(); break;
            case State::getting_ready: break;
            }
        } else if (m.type == Type::phrase) {
            if (m.phrase != expected_ || !valid_phrase(m.text)) { fail(Note::unavailable); return; }
            ++expected_;
            phrases_.push_back({m.phrase, m.text, now});
        }
    }
    // The pipe closed, or could not be opened.
    void disconnected(Note note = Note::stopped) {
        if (!active()) return;
        // Nothing was recorded yet: it never started.
        fail(note == Note::stopped && stage_ == Stage::starting ? Note::unavailable : note);
    }
    void tick(Milliseconds now) {
        if (stage_ == Stage::starting && now - since_ >= kAnswerLimit) { out_.push_back(message(Type::cancel)); fail(Note::unavailable); return; }
        if (stage_ == Stage::finishing && now - heard_ >= kSilentHelperLimit && phrases_.empty()) { fail(Note::stopped); return; }
        if (!held_.empty() && now - held_since_ >= kHeldLimit) end();
    }

    // The next phrase to insert, once the one before it is done. Its edit writes nothing after
    // `arrived` + kInsertLimit.
    std::optional<Phrase> next_phrase() {
        if (inserting_ || phrases_.empty()) return std::nullopt;
        inserting_ = true;
        return phrases_.front();
    }
    static bool too_late(const Phrase& phrase, Milliseconds now) { return now - phrase.arrived > kInsertLimit; }
    bool expects(std::uint32_t number) const { return inserting_ && !phrases_.empty() && phrases_.front().number == number; }
    // What became of it. A phrase the app did not take ends the dictation.
    void inserted(std::uint32_t number, bool ok, const Rect& caret = {}, const Rect& choice = {}) {
        if (!expects(number)) return;
        inserting_ = false; phrases_.pop_front();
        auto m = message(Type::result); m.phrase = number; m.yes = ok; m.avoid = caret; m.choice = choice; out_.push_back(m);
        if (!ok) end(); else settle();
    }

    // The app got the key after all, as in a password field, and so it gets its repeats.
    void passed_on() { swallowed_.reset(); }
    // The key that was last taken is still held down.
    bool swallowing() const { return swallowed_.has_value(); }
    bool holding() const { return !held_.empty(); }
    const std::deque<HeldKey>& held() const { return held_; }
    // True once the held characters are to be entered now.
    bool release_due() const { return release_ && !held_.empty(); }
    std::deque<HeldKey> take_held() { release_ = false; return std::exchange(held_, {}); }
    // They go in where they were typed, as plain letters: the caret is elsewhere now.
    bool moved() const { return moved_; }

private:
    Message message(Type type) const { Message m; m.type = type; m.token = token_; return m; }
    void stop() {
        if (stage_ != Stage::listening) return;
        out_.push_back(message(Type::stop)); stage_ = Stage::finishing;
    }
    void hold(KeyResult& r, HeldKey key, Milliseconds now) {
        r.consumed = true;
        if (key.text.empty()) return; // a dead key: the next key brings the character
        if (held_.empty()) held_since_ = now;
        held_.push_back(std::move(key));
        if (held_.size() >= kHeldCount) end();
    }
    void settle() { if (ended_ && phrases_.empty() && active()) end(); }
    void fail(Note note) { note_ = note; end(); }
    // The held characters go in now.
    void end() { phrases_.clear(); stage_ = Stage::idle; inserting_ = ended_ = false; closed_ = release_ = true; }
    void reset() {
        out_.clear(); phrases_.clear(); held_.clear(); note_ = Note::none;
        inserting_ = ended_ = closed_ = release_ = moved_ = false; expected_ = 1;
    }

    Stage stage_ = Stage::idle;
    Token token_{};
    int mode_ = 0;
    Milliseconds since_ = 0, heard_ = 0, held_since_ = 0;
    std::vector<Message> out_;
    std::deque<Phrase> phrases_;
    std::deque<HeldKey> held_;
    std::uint32_t expected_ = 1;
    std::optional<Press> swallowed_;
    Note note_ = Note::none;
    bool inserting_ = false, ended_ = false, closed_ = false, release_ = false, moved_ = false;
};
}
