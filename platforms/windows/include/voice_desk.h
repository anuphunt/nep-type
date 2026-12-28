#pragma once
// What NepTypeVoice.exe does with a dictation, without Windows: when the microphone is on, one
// library session after another, which app gets which phrase and what the indicator says.
//
// Everything runs on the helper's window thread except three things: the capture calls `audio`,
// one worker thread calls the voice library, and both report back through `post`.
#include "voice_engine.h"
#include "voice_protocol.h"
#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <condition_variable>
#include <deque>
#include <functional>
#include <map>
#include <memory>
#include <mutex>
#include <optional>
#include <thread>
#include <utility>
#include <vector>

namespace neptype::voice {
inline constexpr std::uint32_t kRate = 16000;

// The microphone. start() gives Reason::none, or why it is not open.
class Capture {
public:
    virtual ~Capture() = default;
    using Audio = std::function<void(const std::int16_t*, std::size_t)>;
    virtual Reason start(Audio audio, std::function<void()> lost, std::int32_t& code) = 0;
    virtual void stop() = 0; // no call to `audio` or `lost` after it returns
};
// The connection to one app. A message it cannot take is dropped: its pipe then breaks.
class Client {
public:
    virtual ~Client() = default;
    virtual void send(const Message& message) = 0;
};
struct View {
    enum class Face { hidden, asking, listening, finishing, notice } face = Face::hidden;
    bool practice = false;
    std::string partial;                 // listening: the words so far
    Reason reason = Reason::none;        // notice
    std::int32_t code = 0;               // notice: the library's code, if any
    bool stopping = false;               // notice: the last dictation's phrase is still being written
    std::vector<std::string> missed;     // not inserted; stays until the person closes it
    Rect avoid{}, choice{};
    bool visible() const { return face != Face::hidden || !missed.empty(); }
};
class Display {
public:
    virtual ~Display() = default;
    virtual void show(const View& view) = 0;
};
// The person's choice: nothing (not asked yet), on or off.
class Switch {
public:
    virtual ~Switch() = default;
    virtual std::optional<bool> read() = 0;
    virtual void save(bool on) = 0;
};
struct Limits { // milliseconds; the tests use shorter ones
    std::int64_t silence = 8000, dictation = 300000, begin = 30000, finish = 15000, first_audio = 3000, answer = 10000,
        notice = 4000, partial = 200, level = 100;
};

class VoiceDesk {
public:
    using Clock = std::function<std::int64_t()>;
    VoiceDesk(VoiceEngine& engine, Capture& capture, Display& display, Switch& choice, std::function<void(std::function<void()>)> post, Clock now, Limits limits = {})
        : engine_(engine), capture_(capture), display_(display), switch_(choice), post_(std::move(post)), now_(std::move(now)), limits_(limits),
          worker_([this] { work(); }) {}
    ~VoiceDesk() {
        capture_.stop();
        { std::lock_guard<std::mutex> lock(gate_); quit_ = true; for (auto& d : waiting_) d->cancelled = true; }
        if (current_) abort(*current_);
        for (auto& d : draining_) abort(*d);
        wake_.notify_all(); worker_.join();
    }
    VoiceDesk(const VoiceDesk&) = delete;
    VoiceDesk& operator=(const VoiceDesk&) = delete;

    // For a practice the caller has checked that the client is the installed pad, in front.
    void start(const std::shared_ptr<Client>& client, const Message& request) {
        if (current_) replace();
        const auto choice = switch_.read();
        const bool practice = request.kind == Kind::practice;
        auto d = std::make_shared<Dictation>();
        d->client = client; d->token = request.token; d->practice = practice;
        view_.avoid = request.avoid; view_.choice = {}; view_.practice = practice;
        if (choice && !*choice) { refuse(*d, Reason::switched_off); return; }
        if (const auto code = engine_.ready()) { refuse(*d, Reason::load_failed, code); return; }
        if (stuck_) { refuse(*d, Reason::failed, 0, true); return; }
        current_ = d;
        if (practice) {
            // The model first, so that "listening" is never shown over a load.
            d->since = now_();
            say(*d, State::getting_ready); submit(d);
        } else if (!choice) {
            say(*d, State::asking); view_.face = View::Face::asking; display();
        } else open(d);
    }
    void answer(const Client* client, const Token& token, bool yes) { if (mine(client, token) && asking()) this->answer(yes); }
    // The indicator's own buttons, too.
    void answer(bool yes) {
        if (!asking()) return;
        const auto d = current_;
        if (yes) { if (turned_off()) { switched_off(); return; } switch_.save(true); open(d); return; }
        say(*d, State::declined); drop();
    }
    void stop(const Client* client, const Token& token) { if (mine(client, token)) stop(); }
    void stop() { if (current_ && !asking()) close(Reason::stopped); }
    void cancel(const Client* client, const Token& token) { if (mine(client, token)) cancel(); }
    void cancel() { if (current_) give_up(Reason::cancelled, false); }
    void result(const Client* client, const Message& m) {
        const auto d = find(client, m.token);
        if (!d || d->unanswered.empty() || d->unanswered.front().number != m.phrase) return;
        const auto phrase = std::move(d->unanswered.front());
        d->unanswered.pop_front();
        if (m.yes) {
            if (d == current_) { view_.avoid = m.avoid; view_.choice = m.choice; display(); }
        } else { miss(phrase.text); orphan(*d); if (d == current_) close(Reason::not_inserted); }
        settle(d);
    }
    // The app's pipe closed. What was not inserted is shown.
    void gone(const Client* client) {
        for (const auto& d : all()) {
            if (d->client.get() != client) continue;
            if (d->practice || (d == current_ && asking())) { if (d == current_) give_up(Reason::cancelled, false); continue; }
            orphan(*d); keep_unanswered(*d);
            if (d == current_) close(Reason::not_inserted);
            settle(d);
        }
    }
    // The screen was locked or the session disconnected: only this program can stop an insertion now.
    void lock() {
        if (!current_) return;
        if (current_->practice) { give_up(Reason::session_locked, false); return; }
        if (asking()) { cancel(); return; }
        orphan(*current_); close(Reason::session_locked);
    }
    // The indicator's Close, and what Copy puts on the clipboard.
    void dismiss() { view_.missed.clear(); hide_notice(); }
    // Only the message. Text that was not inserted stays on screen.
    void hide_notice() { if (view_.face == View::Face::notice) view_.face = View::Face::hidden; display(); }
    const std::vector<std::string>& missed() const { return view_.missed; }

    // Nothing is running and nothing is shown.
    bool idle() const { return !current_ && draining_.empty() && !busy_ && !view_.visible(); }

    // Several times a second while idle() is false.
    void tick() {
        const auto now = now_();
        // Turned off in a menu: whatever the dictation is doing, it ends.
        if (current_ && turned_off()) switched_off();
        if (view_.face == View::Face::notice && now >= notice_until_) { view_.face = View::Face::hidden; display(); }
        for (const auto& d : all()) {
            if (!d->unanswered.empty() && now - d->unanswered.front().sent >= limits_.answer) {
                orphan(*d); keep_unanswered(*d);
                if (d == current_) close(Reason::not_inserted);
                settle(d);
            }
        }
        // A copy: each step below can end the dictation.
        const auto d = current_;
        if (!d || asking()) { check_stuck(now); return; }
        if (d->microphone) {
            if (now - d->opened >= limits_.dictation) close(Reason::time_limit);
            else if (!d->heard_audio && now - d->opened >= limits_.first_audio) close(Reason::device_lost);
        }
        if (current_ == d && !d->begun && now - d->since >= limits_.begin) give_up(Reason::load_failed, true);
        check_stuck(now);
    }

private:
    struct Phrase { std::uint32_t number; std::string text; std::int64_t sent; };
    struct Dictation {
        std::shared_ptr<Client> client;
        Token token{};
        bool practice = false;
        // Window thread.
        bool microphone = false, begun = false, orphan = false, worked = false, ended = false;
        std::int64_t opened = 0, since = 0;
        Reason reason = Reason::none; std::int32_t code = 0;
        std::uint32_t sent = 0; bool wrote = false;
        std::deque<Phrase> unanswered;
        std::atomic<bool> heard_audio{false};
        std::int64_t level_at = 0; // capture thread
        // Shared with the worker, under `gate`.
        std::mutex gate;
        std::condition_variable wake;
        std::vector<std::int16_t> audio;
        void* session = nullptr;
        bool open = false, closed = false; // the microphone was opened; no more audio comes
        std::atomic<bool> cancelled{false};
        std::int64_t finishing = 0, finish_limit = 0; // since when `finish` runs, 0 when it does not
    };
    using Ref = std::shared_ptr<Dictation>;

    bool turned_off() { return !switch_.read().value_or(true); }
    void switched_off() { give_up(Reason::switched_off, false); }
    bool asking() const { return view_.face == View::Face::asking; }
    bool mine(const Client* client, const Token& token) const { return current_ && current_->client.get() == client && current_->token == token; }
    std::vector<Ref> all() const { auto list = draining_; if (current_) list.push_back(current_); return list; }
    Ref find(const Client* client, const Token& token) const {
        for (const auto& d : all()) if (d->client.get() == client && d->token == token) return d;
        return nullptr;
    }
    void say(const Dictation& d, State state, Reason reason = Reason::none, std::int32_t code = 0) {
        Message m; m.type = Type::state; m.token = d.token; m.state = state; m.reason = reason; m.code = code;
        if (d.client) d.client->send(m);
    }
    void display() { display_.show(view_); }
    void notice(const Dictation& d, Reason reason, std::int32_t code, bool stopping = false) {
        view_.partial.clear(); view_.face = View::Face::hidden;
        // The practice screen shows its own messages; a dictation that simply ended needs none.
        const bool quiet = d.practice || reason == Reason::none || reason == Reason::stopped || reason == Reason::silence || reason == Reason::cancelled ||
            reason == Reason::not_inserted || reason == Reason::session_locked || reason == Reason::switched_off || reason == Reason::replaced;
        if (!quiet) {
            view_.face = View::Face::notice; view_.reason = reason; view_.code = code; view_.stopping = stopping;
            // A message with something to press or to read out stays longer.
            const bool longer = code || reason == Reason::access_off || reason == Reason::load_failed || reason == Reason::failed;
            notice_until_ = now_() + limits_.notice * (longer ? 3 : 1);
        }
        display();
    }
    void refuse(const Dictation& d, Reason reason, std::int32_t code = 0, bool stopping = false) {
        say(d, State::ended, reason, code); notice(d, reason, code, stopping);
    }
    void miss(const std::string& text) { view_.missed.push_back(text); display(); }
    // From here on its phrases are shown and not sent.
    void orphan(Dictation& d) { d.orphan = true; }
    void keep_unanswered(Dictation& d) { for (const auto& p : d.unanswered) view_.missed.push_back(p.text); if (!d.unanswered.empty()) display(); d.unanswered.clear(); }

    // The indicator first, then the microphone.
    void open(const Ref& d) {
        view_.face = View::Face::listening; view_.partial.clear(); display();
        std::int32_t code = 0;
        Dictation* raw = d.get();
        std::weak_ptr<Dictation> weak = d;
        const auto reason = capture_.start([this, raw, weak](const std::int16_t* samples, std::size_t count) { hear(*raw, weak, samples, count); },
            [this, weak] { post_([this, weak] { if (const auto d = weak.lock(); d && d == current_) close(Reason::device_lost); }); }, code);
        if (reason != Reason::none) {
            { std::lock_guard<std::mutex> lock(d->gate); d->cancelled = d->closed = true; }
            d->wake.notify_all();
            current_.reset(); d->ended = true; refuse(*d, reason, code); return;
        }
        d->microphone = true; d->opened = now_();
        if (!d->practice) d->since = d->opened;
        { std::lock_guard<std::mutex> lock(d->gate); d->open = true; }
        d->wake.notify_all();
        say(*d, State::listening);
        if (!d->practice) submit(d);
    }
    void hear(Dictation& d, const std::weak_ptr<Dictation>& weak, const std::int16_t* samples, std::size_t count) {
        if (!count) return;
        d.heard_audio = true;
        { std::lock_guard<std::mutex> lock(d.gate); if (d.closed) return; d.audio.insert(d.audio.end(), samples, samples + count); }
        d.wake.notify_all();
        if (!d.practice) return;
        const auto now = now_();
        if (now - d.level_at < limits_.level) return;
        d.level_at = now;
        double sum = 0; for (std::size_t i = 0; i < count; ++i) sum += static_cast<double>(samples[i]) * samples[i];
        // -60 dB is silence, -10 dB a loud voice.
        const double decibels = 20 * std::log10(std::sqrt(sum / static_cast<double>(count)) / 32768 + 1e-9);
        const auto level = static_cast<std::uint8_t>(std::clamp((decibels + 60) * 2, 0.0, 100.0));
        post_([this, weak, level] {
            const auto d = weak.lock();
            if (!d || d != current_ || !d->microphone) return;
            Message m; m.type = Type::level; m.token = d->token; m.level = level; d->client->send(m);
        });
    }
    // The microphone off. What was heard so far is still written.
    void close(Reason reason) {
        const auto d = current_;
        if (!d) return;
        if (d->reason == Reason::none) d->reason = reason;
        if (d->microphone) {
            d->microphone = false; capture_.stop();
            view_.face = View::Face::finishing; view_.partial.clear(); display();
            say(*d, State::finishing);
        }
        { std::lock_guard<std::mutex> lock(d->gate); d->closed = true; }
        d->wake.notify_all();
        if (d->practice && !d->begun) give_up(Reason::cancelled, false); // Stop before it listened
    }
    // Ends at once; nothing more is transcribed. `failure`: a session went wrong.
    void give_up(Reason reason, bool failure) {
        const auto d = current_;
        if (!d) return;
        if (d->microphone) { d->microphone = false; capture_.stop(); }
        abort(*d);
        // A phrase the app already has is still answered; one it never got is dropped.
        if (!failure) d->unanswered.clear();
        current_.reset(); d->ended = true;
        say(*d, State::ended, reason, d->code); notice(*d, reason, d->code);
    }
    void drop() { current_->ended = true; current_.reset(); view_.face = View::Face::hidden; display(); }
    // The library is told too; it still runs a transcription to its end, which nothing waits for.
    void abort(Dictation& d) {
        std::lock_guard<std::mutex> lock(d.gate);
        d.cancelled = d.closed = true; d.audio.clear();
        if (d.session) engine_.cancel(d.session);
        d.wake.notify_all();
    }
    // Another app starts: this one ends as if the focus had left it.
    void replace() {
        const auto d = current_;
        if (asking()) { say(*d, State::ended, Reason::replaced); drop(); return; }
        if (d->practice) { give_up(Reason::replaced, false); return; }
        orphan(*d); close(Reason::replaced);
        if (current_ == d) { current_.reset(); draining_.push_back(d); }
        settle(d);
    }
    // Over once the worker is done and the app has answered every phrase.
    void settle(const Ref& d) {
        if (!d->worked || !d->unanswered.empty() || d->ended) return;
        d->ended = true;
        say(*d, State::ended, d->reason, d->code);
        draining_.erase(std::remove(draining_.begin(), draining_.end(), d), draining_.end());
        if (current_ == d) { current_.reset(); notice(*d, d->reason, d->code); }
    }

    // Reports of the worker, on the window thread.
    void loaded(const Ref& d, std::int32_t code) {
        if (d->ended) return;
        if (code) { d->code = code; if (d == current_) give_up(Reason::load_failed, true); return; }
        d->begun = true;
        if (!d->practice || d != current_ || d->microphone || d->closed) return;
        if (turned_off()) switched_off(); else open(d);
    }
    void heard(const Ref& d, std::string partial) {
        if (d != current_ || !d->microphone || d->practice || view_.partial == partial) return;
        view_.partial = std::move(partial); display();
    }
    void phrase(const Ref& d, std::string text, bool limit) {
        if (d->ended || !valid_phrase(text)) return;
        d->wrote = true;
        if (d->orphan) { miss(text); return; }
        Message m; m.type = Type::phrase; m.token = d->token; m.phrase = ++d->sent; m.yes = limit; m.text = text;
        if (!d->practice) d->unanswered.push_back({m.phrase, std::move(text), now_()});
        d->client->send(m);
    }
    // The worker heard why the microphone has to go off.
    void ends(const Ref& d, Reason reason, std::int32_t code) {
        if (d->ended) return;
        if (reason == Reason::silence && !d->wrote) reason = Reason::nothing_heard;
        if (code) d->code = code;
        if (reason == Reason::failed) d->reason = reason;
        if (d == current_) close(reason); else if (d->reason == Reason::none) d->reason = reason;
    }
    void worked(const Ref& d) { d->worked = true; settle(d); }

    // A `finish` that does not return: the dictation ends, and the library is not used until it has.
    void check_stuck(std::int64_t now) {
        Ref d; bool over = false;
        { std::lock_guard<std::mutex> lock(gate_); d = running_; }
        if (d) { std::lock_guard<std::mutex> lock(d->gate); over = d->finishing && now - d->finishing >= d->finish_limit; }
        if (!over || stuck_) return;
        stuck_ = true;
        if (d == current_) { d->code = NEPTYPE_VOICE_RUNTIME; give_up(Reason::failed, true); }
        else if (!d->ended) {
            abort(*d); d->ended = true; say(*d, State::ended, Reason::failed, NEPTYPE_VOICE_RUNTIME);
            draining_.erase(std::remove(draining_.begin(), draining_.end(), d), draining_.end());
        }
        // One that waits behind it cannot begin.
        if (current_ && !asking() && !current_->begun) { current_->code = NEPTYPE_VOICE_RUNTIME; give_up(Reason::failed, true); }
    }

    // The worker: one dictation after another, one session after another.
    void submit(const Ref& d) {
        busy_ = true;
        { std::lock_guard<std::mutex> lock(gate_); waiting_.push_back(d); }
        wake_.notify_all();
    }
    void work() {
        for (;;) {
            Ref d;
            {
                std::unique_lock<std::mutex> lock(gate_);
                running_.reset();
                wake_.wait(lock, [&] { return quit_ || !waiting_.empty(); });
                if (quit_) return;
                d = std::move(waiting_.front()); waiting_.pop_front(); running_ = d;
            }
            run(d);
            { std::lock_guard<std::mutex> lock(d->gate); d->audio = {}; }
            bool more = false;
            { std::lock_guard<std::mutex> lock(gate_); running_.reset(); more = !waiting_.empty(); }
            post_([this, d, more] { if (!more) busy_ = waiting(); stuck_ = false; worked(d); });
        }
    }
    bool waiting() { std::lock_guard<std::mutex> lock(gate_); return running_ || !waiting_.empty(); }
    void run(const Ref& d) {
        if (d->cancelled) return;
        const auto code = engine_.load();
        post_([this, d, code] { loaded(d, code); });
        if (code) return;
        if (d->practice) { // until the window thread has opened the microphone
            std::unique_lock<std::mutex> lock(d->gate);
            d->wake.wait(lock, [&] { return d->open || d->closed; });
        }
        while (!d->cancelled && session(d)) {}
    }
    // One phrase. False when the dictation is over.
    bool session(const Ref& d) {
        void* session = engine_.start(kRate);
        if (!session) { const auto code = engine_.last_error(); post_([this, d, code] { ends(d, Reason::failed, code); }); return false; }
        { std::lock_guard<std::mutex> lock(d->gate); d->session = session; }
        std::int64_t fed = 0; std::int64_t shown = 0;
        int32_t state = NEPTYPE_VOICE_WAITING; bool spoke = false;
        std::vector<std::int16_t> chunk;
        while (!d->cancelled) {
            {
                std::unique_lock<std::mutex> lock(d->gate);
                // 100 ms at a time, and the rest once the microphone is off.
                d->wake.wait(lock, [&] { return d->cancelled || d->closed || d->audio.size() >= kRate / 10; });
                const auto take = std::min<std::size_t>(d->audio.size(), kRate / 10);
                chunk.assign(d->audio.begin(), d->audio.begin() + static_cast<std::ptrdiff_t>(take));
                std::fill(d->audio.begin(), d->audio.begin() + static_cast<std::ptrdiff_t>(take), std::int16_t{0});
                d->audio.erase(d->audio.begin(), d->audio.begin() + static_cast<std::ptrdiff_t>(take));
            }
            if (d->cancelled || chunk.empty()) break; // the microphone is off and all of it was fed
            state = engine_.feed(session, chunk.data(), static_cast<int32_t>(chunk.size()));
            fed += static_cast<std::int64_t>(chunk.size()) * 1000 / kRate;
            if (state != NEPTYPE_VOICE_WAITING) spoke = true;
            if (state < 0 || state == NEPTYPE_VOICE_END_OF_SPEECH || state == NEPTYPE_VOICE_LIMIT_REACHED) break;
            if (!spoke && fed >= limits_.silence) break;
            if (const auto now = now_(); now - shown >= limits_.partial) {
                shown = now;
                if (auto partial = engine_.partial(session); valid_phrase(partial)) post_([this, d, partial = std::move(partial)] { heard(d, partial); });
            }
        }
        std::fill(chunk.begin(), chunk.end(), std::int16_t{0});
        if (state < 0) post_([this, d, state] { ends(d, Reason::failed, state); });
        else if (state == NEPTYPE_VOICE_LIMIT_REACHED) post_([this, d] { ends(d, Reason::length_limit, 0); });
        else if (!spoke && fed >= limits_.silence) post_([this, d] { ends(d, Reason::silence, 0); });
        else if (d->practice) post_([this, d] { ends(d, Reason::stopped, 0); }); // a practice is one phrase
        Finished result;
        if (state >= 0) {
            { std::lock_guard<std::mutex> lock(d->gate); d->finishing = now_(); d->finish_limit = std::max(limits_.finish, fed / 4); }
            result = engine_.finish(session);
        }
        { std::lock_guard<std::mutex> lock(d->gate); d->finishing = 0; d->session = nullptr; }
        engine_.destroy(session);
        if (d->cancelled || state < 0) return false;
        switch (result.status) {
        case Finished::Status::ok: case Finished::Status::limit: {
            const bool limit = result.status == Finished::Status::limit;
            post_([this, d, text = std::move(result.text), limit] { phrase(d, text, limit); });
            if (limit) post_([this, d] { ends(d, Reason::length_limit, 0); });
            if (limit || d->practice) return false;
            std::lock_guard<std::mutex> lock(d->gate);
            return !d->closed || !d->audio.empty();
        }
        case Finished::Status::no_speech: post_([this, d] { ends(d, Reason::silence, 0); }); return false;
        default: post_([this, d, code = result.code] { ends(d, Reason::failed, code); }); return false;
        }
    }

    VoiceEngine& engine_; Capture& capture_; Display& display_; Switch& switch_;
    std::function<void(std::function<void()>)> post_;
    Clock now_;
    const Limits limits_;
    Ref current_;                 // the one the indicator shows
    std::vector<Ref> draining_;   // earlier ones, still being written
    View view_;
    std::int64_t notice_until_ = 0;
    bool busy_ = false, stuck_ = false;
    std::mutex gate_;
    std::condition_variable wake_;
    std::deque<Ref> waiting_;
    Ref running_;
    bool quit_ = false;
    std::thread worker_; // last: it uses everything above
};
}
