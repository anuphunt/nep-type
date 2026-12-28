// The helper's dictation with a made-up voice library and microphone.
#include "voice_desk.h"
#include <cstdio>
#include <cstdlib>
#include <set>
using namespace neptype::voice;
#define CHECK(x) do { if (!(x)) { std::fprintf(stderr, "%s:%d: %s\n", __FILE__, __LINE__, #x); std::exit(1); } } while (0)

// Audio of value 1 is speech, 0 silence, 2 ends a phrase, 3 reaches the limit, 4 fails.
struct Engine final : VoiceEngine {
    struct Session { int spoken = 0; bool ended = false, limit = false; };
    std::atomic<int> sessions{0}, open{0}, most{0}, loads{0}, finishes{0};
    std::atomic<bool> hold_finish{false}, hold_load{false}, silent_text{false};
    std::atomic<bool> no_session{false};
    std::atomic<int32_t> missing{0}, bad_load{0}, bad_finish{0};
    int32_t ready() override { return missing; }
    int32_t load() override { ++loads; while (hold_load) std::this_thread::sleep_for(std::chrono::milliseconds(1)); if (bad_load) missing = bad_load.load(); return bad_load; }
    std::string model() override { return "test"; }
    void* start(uint32_t) override { if (no_session) return nullptr; ++sessions; most = std::max<int>(most, ++open); return new Session; }
    int32_t feed(void* s, const int16_t* a, int32_t n) override {
        auto& x = *static_cast<Session*>(s);
        for (int32_t i = 0; i < n; ++i) {
            if (a[i] == 1) ++x.spoken;
            else if (a[i] == 2) return NEPTYPE_VOICE_END_OF_SPEECH;
            else if (a[i] == 3) { x.limit = true; return NEPTYPE_VOICE_LIMIT_REACHED; }
            else if (a[i] == 4) return NEPTYPE_VOICE_RUNTIME;
        }
        return x.spoken ? NEPTYPE_VOICE_SPEECH : NEPTYPE_VOICE_WAITING;
    }
    std::string partial(void* s) override { return static_cast<Session*>(s)->spoken ? "…" : ""; }
    Finished finish(void* s) override {
        ++finishes; while (hold_finish) std::this_thread::sleep_for(std::chrono::milliseconds(1));
        auto& x = *static_cast<Session*>(s); Finished f;
        if (bad_finish) { f.code = bad_finish; return f; }
        if (!x.spoken || silent_text) { f.status = Finished::Status::no_speech; return f; }
        f.status = x.limit ? Finished::Status::limit : Finished::Status::ok; f.text = "text" + std::to_string(x.spoken / 100); return f;
    }
    void cancel(void*) override {}
    void destroy(void* s) override { delete static_cast<Session*>(s); --open; }
    int32_t last_error() override { return no_session ? NEPTYPE_VOICE_RUNTIME : 0; }
};
struct Mic final : Capture {
    Audio audio; std::function<void()> lost; Reason problem = Reason::none; int starts = 0; bool on = false;
    Reason start(Audio a, std::function<void()> l, std::int32_t&) override { ++starts; if (problem != Reason::none) return problem; audio = std::move(a); lost = std::move(l); on = true; return Reason::none; }
    void stop() override { on = false; }
};
struct Screen final : Display { View view; bool face_before_microphone = true; Mic* mic = nullptr; void show(const View& v) override { view = v; if (mic && mic->on && v.face != View::Face::listening) face_before_microphone = false; } };
struct Choice final : Switch { std::optional<bool> on = true; std::optional<bool> read() override { return on; } int saves = 0; void save(bool v) override { ++saves; on = v; } };
struct App final : Client {
    std::vector<Message> got; void send(const Message& m) override { got.push_back(m); }
    int count(State s) const { int n = 0; for (const auto& m : got) n += m.type == Type::state && m.state == s; return n; }
    std::vector<std::string> phrases() const { std::vector<std::string> out; for (const auto& m : got) if (m.type == Type::phrase) out.push_back(m.text); return out; }
    Reason reason() const { for (auto i = got.rbegin(); i != got.rend(); ++i) if (i->type == Type::state && i->state == State::ended) return i->reason; return Reason::none; }
};
struct Bench {
    Engine engine; Mic mic; Screen screen; Choice choice;
    std::mutex gate; std::deque<std::function<void()>> posted; std::atomic<std::int64_t> now{1000};
    std::unique_ptr<VoiceDesk> desk;
    std::shared_ptr<App> app = std::make_shared<App>();
    explicit Bench() {
        screen.mic = &mic;
        desk = std::make_unique<VoiceDesk>(engine, mic, screen, choice, [this](std::function<void()> f) { std::lock_guard<std::mutex> l(gate); posted.push_back(std::move(f)); }, [this] { return now.load(); });
    }
    ~Bench() { engine.hold_finish = engine.hold_load = false; desk.reset(); CHECK(engine.open == 0 && engine.most <= 1); }
    void pump() { for (;;) { std::function<void()> f; { std::lock_guard<std::mutex> l(gate); if (posted.empty()) return; f = std::move(posted.front()); posted.pop_front(); } f(); } }
    template<class F> bool until(F done) { for (int i = 0; i < 3000; ++i) { pump(); if (done()) return true; std::this_thread::sleep_for(std::chrono::milliseconds(1)); } return false; }
    Message request(std::uint8_t n, Kind kind = Kind::dictation) { Message m; m.type = Type::start; m.token[0] = n; m.kind = kind; return m; }
    void start(std::uint8_t n = 1) { desk->start(app, request(n)); }
    void say(int value, int ms = 100) { std::vector<std::int16_t> a(static_cast<std::size_t>(16 * ms), static_cast<std::int16_t>(value)); mic.audio(a.data(), a.size()); }
    void took(std::uint32_t n, bool yes = true, std::uint8_t t = 1) { Message m; m.type = Type::result; m.token[0] = t; m.phrase = n; m.yes = yes; desk->result(app.get(), m); }
    void stop() { desk->stop(); }
};

int main() {
    { // Three phrases, one session after another, and speech during a finish is not lost.
        Bench b; b.start(); CHECK(b.mic.on && b.screen.view.face == View::Face::listening && b.app->count(State::listening) == 1);
        b.engine.hold_finish = true;
        b.say(1); b.say(2); CHECK(b.until([&] { return b.engine.finishes == 1; }));
        b.say(1); b.say(1); b.say(2); b.say(1); b.engine.hold_finish = false;
        CHECK(b.until([&] { return b.app->phrases().size() == 2; }));
        b.took(1); b.took(2); b.stop(); CHECK(!b.mic.on);
        CHECK(b.until([&] { return b.app->phrases().size() == 3; })); CHECK(b.app->count(State::ended) == 0); // still to be inserted
        b.took(3); CHECK(b.app->count(State::ended) == 1 && b.app->reason() == Reason::stopped);
        CHECK((b.app->phrases() == std::vector<std::string>{"text16", "text32", "text16"}));
        CHECK(b.until([&] { return b.desk->idle(); }) && b.screen.face_before_microphone);
    }
    { // Eight seconds without speech.
        Bench b; b.start(); for (int i = 0; i < 80; ++i) b.say(0);
        CHECK(b.until([&] { return b.app->count(State::ended) == 1; })); CHECK(b.app->reason() == Reason::nothing_heard && !b.mic.on && b.screen.view.face == View::Face::notice);
        b.now += 5000; b.desk->tick(); CHECK(b.desk->idle());
    }
    { // Silence after a phrase ends quietly.
        Bench b; b.start(); b.say(1); b.say(2); CHECK(b.until([&] { return b.app->phrases().size() == 1; })); b.took(1);
        for (int i = 0; i < 80; ++i) b.say(0);
        CHECK(b.until([&] { return b.app->count(State::ended) == 1; })); CHECK(b.app->reason() == Reason::silence && !b.screen.view.visible());
    }
    { // The longest phrase: its text comes, then the end.
        Bench b; b.start(); b.say(1); b.say(3); CHECK(b.until([&] { return b.app->phrases().size() == 1; })); b.took(1);
        CHECK(b.until([&] { return b.app->count(State::ended) == 1; }) && b.app->reason() == Reason::length_limit);
    }
    { // A session that fails keeps what came before it.
        Bench b; b.start(); b.say(1); b.say(2); b.say(4);
        CHECK(b.until([&] { return !b.mic.on; })); b.took(1); CHECK(b.until([&] { return b.app->count(State::ended) == 1; }));
        CHECK(b.app->reason() == Reason::failed && b.app->phrases().size() == 1 && b.screen.view.code == NEPTYPE_VOICE_RUNTIME);
    }
    { // Cancel during a finish: nothing more, and the next dictation records at once.
        Bench b; b.start(); b.engine.hold_finish = true; b.say(1); b.say(2); CHECK(b.until([&] { return b.engine.finishes == 1; }));
        b.desk->cancel(); CHECK(!b.mic.on && b.app->reason() == Reason::cancelled);
        b.start(2); CHECK(b.mic.on); b.say(1); b.say(1); b.engine.hold_finish = false; b.stop();
        CHECK(b.until([&] { return b.app->phrases().size() == 1; })); CHECK(b.app->phrases()[0] == "text32" && b.app->got.back().token[0] == 2);
        b.took(1, true, 2); CHECK(b.until([&] { return b.desk->idle(); }));
    }
    { // A dictation that waits too long for the one before it ends.
        Bench b; b.start(); b.engine.hold_finish = true; b.say(1); b.say(2); CHECK(b.until([&] { return b.engine.finishes == 1; }));
        b.desk->cancel(); b.now += 1000; b.start(2); b.say(1); b.now += 14000; b.desk->tick();
        CHECK(!b.mic.on && b.app->reason() == Reason::failed);
    }
    { // A finish that does not return: an error, and no microphone until it has.
        Bench b; b.start(); b.engine.hold_finish = true; b.say(1); b.say(2); CHECK(b.until([&] { return b.engine.finishes == 1; }));
        b.say(1); b.now += 14999; b.desk->tick(); CHECK(b.mic.on); b.now += 1; b.desk->tick(); CHECK(!b.mic.on && b.app->reason() == Reason::failed);
        const int starts = b.mic.starts; b.start(2); CHECK(b.mic.starts == starts && b.screen.view.stopping);
        b.engine.hold_finish = false; CHECK(b.until([&] { b.start(3); return b.mic.on; })); CHECK(b.app->phrases().empty());
    }
    { // Not inserted: the microphone goes off, the rest is transcribed and shown.
        Bench b; b.start(); b.say(1); b.say(2); CHECK(b.until([&] { return b.app->phrases().size() == 1; }));
        b.say(1); b.say(1); b.took(1, false); CHECK(!b.mic.on);
        CHECK(b.until([&] { return b.desk->missed().size() == 2; })); CHECK((b.desk->missed() == std::vector<std::string>{"text16", "text32"}));
        CHECK(b.until([&] { return b.app->count(State::ended) == 1; }) && !b.desk->idle()); b.desk->dismiss(); CHECK(b.until([&] { return b.desk->idle(); }));
    }
    { // The app went away with a phrase on its way.
        Bench b; b.start(); b.say(1); b.say(2); CHECK(b.until([&] { return b.app->phrases().size() == 1; }));
        b.say(1); b.desk->gone(b.app.get()); CHECK(!b.mic.on && b.until([&] { return b.desk->missed().size() == 2; }));
    }
    { // An app that never answers.
        Bench b; b.start(); b.say(1); b.say(2); CHECK(b.until([&] { return b.app->phrases().size() == 1; }));
        b.now += 9999; b.desk->tick(); CHECK(b.mic.on && b.screen.view.face == View::Face::listening); // shown for as long as it records
        b.now += 1; b.desk->tick(); CHECK(!b.mic.on && b.desk->missed().size() == 1);
    }
    { // Locked: nothing more is sent to the app.
        Bench b; b.start(); b.say(1); b.desk->lock(); CHECK(!b.mic.on && b.until([&] { return b.desk->missed().size() == 1; })); CHECK(b.app->phrases().empty());
    }
    { // Five minutes, whatever the library says.
        Bench b; b.start(); b.say(1); CHECK(b.until([&] { return b.engine.sessions == 1; })); b.pump(); b.now += 299999; b.desk->tick(); CHECK(b.mic.on); b.now += 1; b.desk->tick(); CHECK(!b.mic.on);
        CHECK(b.until([&] { return b.app->phrases().size() == 1; })); b.took(1); CHECK(b.until([&] { return b.app->reason() == Reason::time_limit; }));
    }
    { // No audio at all, and a device that goes away.
        Bench b; b.start(); b.now += 3000; b.desk->tick(); CHECK(!b.mic.on && b.until([&] { return b.app->reason() == Reason::device_lost; }));
        b.start(2); b.say(1); b.mic.lost(); CHECK(b.until([&] { return b.app->phrases().size() == 1; })); CHECK(!b.mic.on);
    }
    { // The question comes first, and nothing is recorded or loaded before the answer.
        Bench b; b.choice.on.reset(); b.start(); CHECK(b.screen.view.face == View::Face::asking && !b.mic.starts && !b.engine.loads && b.app->count(State::asking) == 1);
        Message m = b.request(9); b.desk->answer(b.app.get(), m.token, true); CHECK(!b.mic.on); // another dictation's answer
        b.desk->answer(true); CHECK(b.mic.on && b.choice.on == true);
        b.desk->cancel(); b.choice.on.reset(); b.start(2); b.desk->answer(false); CHECK(!b.mic.on && !b.choice.on && b.app->count(State::declined) == 1);
        b.start(3); b.desk->cancel(); CHECK(!b.choice.on && !b.mic.on);
        b.choice.on = false; b.start(4); CHECK(!b.mic.on && b.app->reason() == Reason::switched_off && !b.screen.view.visible());
    }
    { // Microphone trouble, a missing file, a model that does not load.
        Bench b; b.mic.problem = Reason::access_off; b.start(); CHECK(b.app->reason() == Reason::access_off && b.screen.view.reason == Reason::access_off);
        b.mic.problem = Reason::none; b.engine.missing = -8; b.start(2); CHECK(b.mic.starts == 1 && b.app->reason() == Reason::load_failed);
        b.engine.missing = 0; b.engine.bad_load = -2; b.start(3); CHECK(b.until([&] { return b.app->count(State::ended) == 3; })); CHECK(!b.mic.on && b.screen.view.code == -2);
    }
    { // Another app starts: the first one's text is shown, the second one's sent.
        Bench b; auto second = std::make_shared<App>(); b.start(); b.engine.hold_finish = true; b.say(1); b.say(2); CHECK(b.until([&] { return b.engine.finishes == 1; }));
        b.desk->start(second, b.request(2)); CHECK(b.mic.on && b.mic.starts == 2); b.say(1); b.say(1); b.engine.hold_finish = false;
        b.desk->stop(); CHECK(b.until([&] { return second->phrases().size() == 1; }));
        CHECK(second->phrases()[0] == "text32" && b.desk->missed().size() == 1 && b.desk->missed()[0] == "text16" && b.app->phrases().empty() && b.app->reason() == Reason::replaced);
    }
    { // Practice: the model first, a level, one phrase that is never put on the not-inserted list.
        Bench b; b.engine.hold_load = true; b.desk->start(b.app, b.request(1, Kind::practice)); CHECK(!b.mic.on && b.app->count(State::getting_ready) == 1);
        b.engine.hold_load = false; CHECK(b.until([&] { return b.mic.on; })); b.say(1); b.say(2);
        CHECK(b.until([&] { return b.app->count(State::ended) == 1; })); CHECK(b.app->phrases().size() == 1 && !b.mic.on && b.desk->missed().empty());
        bool level = false; for (const auto& m : b.app->got) level |= m.type == Type::level; CHECK(level);
        b.desk->start(b.app, b.request(2, Kind::practice)); CHECK(b.until([&] { return b.mic.on; })); b.say(1); b.desk->gone(b.app.get()); CHECK(!b.mic.on && b.desk->missed().empty());
        b.desk->start(b.app, b.request(3, Kind::practice)); CHECK(b.until([&] { return b.mic.on; })); b.stop(); CHECK(b.until([&] { return b.app->reason() == Reason::stopped; }) && b.app->phrases().size() == 1);
    }
    { // Switched off while it records.
        Bench b; b.start(); b.say(1); b.choice.on = false; b.desk->tick(); CHECK(!b.mic.on && b.app->reason() == Reason::switched_off); CHECK(b.until([&] { return b.desk->idle(); })); CHECK(b.app->phrases().empty());
    }
    { // Switched off while the last phrase is being written: it is not typed any more.
        Bench b; b.start(); b.engine.hold_finish = true; b.say(1); b.stop(); CHECK(b.until([&] { return b.engine.finishes == 1; }));
        b.choice.on = false; b.desk->tick(); CHECK(b.app->reason() == Reason::switched_off && !b.screen.view.visible());
        b.engine.hold_finish = false; CHECK(b.until([&] { return b.desk->idle(); })); CHECK(b.app->phrases().empty() && b.desk->missed().empty());
    }
    { // Switched off while a practice gets ready, with and without a tick in between.
        for (const bool ticks : {true, false}) {
            Bench b; b.engine.hold_load = true; b.desk->start(b.app, b.request(1, Kind::practice)); b.choice.on = false; if (ticks) b.desk->tick();
            b.engine.hold_load = false; CHECK(b.until([&] { return b.desk->idle(); })); CHECK(b.mic.starts == 0 && b.app->reason() == Reason::switched_off);
        }
    }
    { // Switched off while the question is on screen: a yes that comes late does not turn it on again.
        for (const bool ticks : {true, false}) {
            Bench b; b.choice.on.reset(); b.start(); CHECK(b.screen.view.face == View::Face::asking); b.choice.on = false; if (ticks) b.desk->tick();
            b.desk->answer(true); CHECK(b.mic.starts == 0 && b.choice.on == false && b.app->reason() == Reason::switched_off && !b.screen.view.visible());
        }
    }
    { // The way to the settings hides the message, not the words that were not typed.
        Bench b; b.start(); b.say(1); b.say(2); CHECK(b.until([&] { return b.app->phrases().size() == 1; })); b.took(1, false); CHECK(b.until([&] { return b.desk->missed().size() == 1; }));
        CHECK(b.until([&] { return b.app->count(State::ended) == 1; }));
        b.mic.problem = Reason::access_off; b.start(2); CHECK(b.screen.view.face == View::Face::notice && b.screen.view.missed.size() == 1);
        b.desk->hide_notice(); CHECK(b.screen.view.face == View::Face::hidden && b.screen.view.missed.size() == 1);
        b.desk->dismiss(); CHECK(!b.screen.view.visible());
    }
    // Two phrases on their way when the microphone goes off: one being written, one just heard.
    const auto two = [](Bench& b) {
        b.start(); b.say(1); CHECK(b.until([&] { return b.engine.sessions == 1; })); b.pump(); b.now += 295000; b.desk->tick(); CHECK(b.mic.on);
        b.engine.hold_finish = true; b.say(2); CHECK(b.until([&] { return b.engine.finishes == 1; })); b.say(1); b.say(1);
    };
    for (const bool time : {false, true}) { // Stop or a typed character, and the 5 minutes
        Bench b; two(b); if (time) { b.now += 5000; b.desk->tick(); } else b.stop();
        CHECK(!b.mic.on && b.app->count(State::ended) == 0); b.engine.hold_finish = false;
        CHECK(b.until([&] { return b.app->phrases().size() == 2; })); b.took(1); CHECK(b.app->count(State::ended) == 0); b.took(2);
        CHECK(b.until([&] { return b.app->count(State::ended) == 1; }) && b.app->reason() == (time ? Reason::time_limit : Reason::stopped));
        CHECK((b.app->phrases() == std::vector<std::string>{"text16", "text32"}) && b.desk->missed().empty());
    }
    { // The focus went elsewhere then: both are shown, none is sent.
        Bench b; two(b); b.desk->gone(b.app.get()); CHECK(!b.mic.on); b.engine.hold_finish = false;
        CHECK(b.until([&] { return b.desk->missed().size() == 2; })); CHECK((b.desk->missed() == std::vector<std::string>{"text16", "text32"}) && b.app->phrases().empty());
    }
    { // The library starts no session.
        Bench b; b.engine.no_session = true; b.start(); b.say(1); CHECK(b.until([&] { return b.app->count(State::ended) == 1; }));
        CHECK(!b.mic.on && b.app->reason() == Reason::failed && b.screen.view.code == NEPTYPE_VOICE_RUNTIME && b.app->phrases().empty());
    }
    { // Noise that turned out not to be speech, first and after a phrase.
        Bench b; b.engine.silent_text = true; b.start(); b.say(1); b.say(2); CHECK(b.until([&] { return b.app->count(State::ended) == 1; }));
        CHECK(!b.mic.on && b.app->reason() == Reason::nothing_heard && b.app->phrases().empty());
        b.engine.silent_text = false; b.start(2); b.say(1); b.say(2); CHECK(b.until([&] { return b.app->phrases().size() == 1; })); b.took(1, true, 2);
        b.engine.silent_text = true; b.say(1); b.say(2); CHECK(b.until([&] { return b.app->count(State::ended) == 2; })); CHECK(!b.mic.on && b.app->reason() == Reason::silence && b.app->phrases().size() == 1);
    }
    { // A transcription that ends with an error.
        Bench b; b.engine.bad_finish = -4; b.start(); b.say(1); b.say(2); CHECK(b.until([&] { return b.app->count(State::ended) == 1; }));
        CHECK(!b.mic.on && b.app->reason() == Reason::failed && b.screen.view.code == -4 && b.app->phrases().empty());
    }
    { // Switched off after one phrase: that one stays, nothing follows it.
        Bench b; b.start(); b.say(1); b.say(2); CHECK(b.until([&] { return b.app->phrases().size() == 1; })); b.took(1);
        b.say(1); b.choice.on = false; b.desk->tick(); CHECK(!b.mic.on && b.app->reason() == Reason::switched_off); CHECK(b.until([&] { return b.desk->idle(); }));
        CHECK(b.app->phrases().size() == 1 && b.desk->missed().empty());
    }
    { // What is said while the model loads is kept.
        Bench b; b.engine.hold_load = true; b.start(); CHECK(b.mic.on); b.say(1); b.say(1); b.say(1); b.now += 29999; b.desk->tick(); CHECK(b.mic.on && b.engine.sessions == 0);
        b.engine.hold_load = false; b.stop(); CHECK(b.until([&] { return b.app->phrases().size() == 1; })); CHECK(b.app->phrases()[0] == "text48"); b.took(1);
    }
    { // A load that takes 30 seconds: the audio is dropped.
        Bench b; b.engine.hold_load = true; b.start(); b.say(1); b.now += 30000; b.desk->tick(); CHECK(!b.mic.on && b.app->reason() == Reason::load_failed);
        b.engine.hold_load = false; CHECK(b.until([&] { b.now += 20000; b.desk->tick(); return b.desk->idle(); })); CHECK(b.engine.sessions == 0 && b.app->phrases().empty() && b.desk->missed().empty());
    }
    { // After a failed load the next press opens no microphone and loads nothing.
        Bench b; b.engine.bad_load = -2; b.start(); b.say(1); CHECK(b.until([&] { return b.app->count(State::ended) == 1; })); CHECK(b.mic.starts == 1 && b.app->phrases().empty());
        b.start(2); CHECK(b.mic.starts == 1 && b.engine.loads == 1 && b.app->reason() == Reason::load_failed && b.screen.view.code == -2);
    }
    // Practice never asks and never changes the switch, however it ends.
    const auto practise = [](Bench& b, bool listen = true) { b.choice.on.reset(); b.desk->start(b.app, b.request(1, Kind::practice)); if (listen) CHECK(b.until([&] { return b.mic.on; })); };
    const auto over = [](Bench& b, Reason reason, std::size_t phrases = 0) {
        CHECK(b.until([&] { return b.app->count(State::ended) == 1; })); b.engine.hold_load = b.engine.hold_finish = false; CHECK(b.until([&] { b.now += 1000; b.desk->tick(); return b.desk->idle(); }));
        CHECK(!b.mic.on && b.app->count(State::ended) == 1 && b.app->reason() == reason); CHECK(b.app->phrases().size() == phrases && b.desk->missed().empty());
        CHECK(!b.choice.on && !b.choice.saves && b.app->count(State::asking) == 0); CHECK(b.screen.face_before_microphone);
    };
    { Bench b; practise(b); b.say(1); b.say(3); over(b, Reason::length_limit, 1); } // the longest phrase, 120 seconds
    { Bench b; practise(b); for (int i = 0; i < 80; ++i) b.say(0); over(b, Reason::nothing_heard); }
    for (const auto reason : {Reason::access_off, Reason::no_microphone}) { Bench b; b.mic.problem = reason; practise(b, false); over(b, reason); }
    { Bench b; b.engine.bad_load = -2; practise(b, false); over(b, Reason::load_failed); CHECK(b.mic.starts == 0); }
    { Bench b; b.engine.missing = -8; practise(b, false); over(b, Reason::load_failed); CHECK(b.mic.starts == 0 && b.engine.loads == 0); }
    { Bench b; practise(b); b.say(1); b.desk->lock(); CHECK(!b.mic.on); over(b, Reason::session_locked); }
    { Bench b; b.engine.hold_load = true; practise(b, false); b.desk->cancel(); over(b, Reason::cancelled); CHECK(b.mic.starts == 0); }
    { Bench b; practise(b); b.say(1); b.desk->cancel(); CHECK(!b.mic.on); over(b, Reason::cancelled); }
    { Bench b; b.engine.hold_finish = true; practise(b); b.say(1); b.stop(); CHECK(b.until([&] { return b.engine.finishes == 1; })); CHECK(b.app->count(State::finishing) == 1); b.desk->cancel(); over(b, Reason::cancelled); }
    std::puts("voice desk tests passed");
}
