#pragma once
// The practice screen's states, driven only by what the helper reports to the pad.
#include "voice_client_state.h"

namespace neptype::voice {
enum class Practice { start, getting_ready, listening, writing, success, nothing_heard, microphone_off, unavailable, failed };

class PracticeState {
public:
    static constexpr Milliseconds kAnswerLimit = 5000, kLoadLimit = 30000;
    Practice screen() const { return screen_; }
    Reason cause() const { return cause_; }     // failed: what to say
    int level() const { return level_; }        // listening
    // Helper work under way: leaving the screen has to end it.
    bool busy() const { return screen_ == Practice::getting_ready || screen_ == Practice::listening || screen_ == Practice::writing; }
    const std::string& heard() const { return heard_; }
    std::vector<Message> take_messages() { return std::exchange(out_, {}); }
    bool take_closed() { return std::exchange(closed_, false); }

    // The microphone control. True: open the pipe and send the messages.
    bool press(const Token& token, const Rect& window, Milliseconds now) {
        if (screen_ == Practice::listening) { out_.push_back(message(Type::stop)); return false; }
        if (busy() || screen_ == Practice::unavailable) return false;
        token_ = token; since_ = now; answered_ = false; heard_.clear(); cause_ = Reason::none; level_ = 0;
        out_.clear(); closed_ = false;
        auto m = message(Type::start); m.kind = Kind::practice; m.avoid = window; out_.push_back(m);
        screen_ = Practice::getting_ready;
        return true;
    }
    // Not now, closing, another app in front.
    void leave() {
        if (busy()) { out_.push_back(message(Type::cancel)); finish(Practice::start); }
        heard_.clear();
        if (screen_ != Practice::unavailable) screen_ = Practice::start;
    }
    // Back from Windows' microphone page.
    void returned() { if (screen_ == Practice::microphone_off) screen_ = Practice::start; }

    void received(const Message& m) {
        if (!busy()) return;
        if (m.type == Type::ready) { answered_ = true; if (m.code) finish(Practice::unavailable); return; }
        if (m.token != token_) return;
        if (m.type == Type::level) { if (screen_ == Practice::listening) level_ = m.level; return; }
        if (m.type == Type::phrase) {
            if (m.phrase != 1 || !valid_phrase(m.text) || !heard_.empty()) { finish(Practice::failed); return; }
            heard_ = m.text; finish(Practice::success); return;
        }
        if (m.type != Type::state) return;
        switch (m.state) {
        case State::listening: if (screen_ == Practice::getting_ready) screen_ = Practice::listening; break;
        case State::finishing: if (screen_ == Practice::listening) screen_ = Practice::writing; break;
        case State::ended: ended(m.reason); break;
        case State::asking: case State::declined: case State::getting_ready: break;
        }
    }
    void disconnected(bool never_answered) { if (busy()) finish(never_answered || !answered_ ? Practice::unavailable : Practice::failed); }
    void tick(Milliseconds now) {
        if (screen_ != Practice::getting_ready) return;
        if (now - since_ >= (answered_ ? kLoadLimit : kAnswerLimit)) { out_.push_back(message(Type::cancel)); finish(Practice::unavailable); }
    }

private:
    Message message(Type type) const { Message m; m.type = type; m.token = token_; return m; }
    void finish(Practice screen) { screen_ = screen; closed_ = true; level_ = 0; }
    void ended(Reason reason) {
        switch (reason) {
        case Reason::cancelled: case Reason::session_locked: case Reason::switched_off: case Reason::replaced: finish(Practice::start); break;
        case Reason::silence: case Reason::nothing_heard: case Reason::stopped: case Reason::length_limit: finish(Practice::nothing_heard); break;
        case Reason::access_off: finish(Practice::microphone_off); break;
        case Reason::load_failed: finish(Practice::unavailable); break;
        default: cause_ = reason; finish(Practice::failed); break;
        }
    }
    Practice screen_ = Practice::start;
    Reason cause_ = Reason::none;
    Token token_{};
    Milliseconds since_ = 0;
    int level_ = 0;
    bool answered_ = false, closed_ = false;
    std::string heard_;
    std::vector<Message> out_;
};
}
