// The pipe's messages and the two sides that only follow states: an app and the practice screen.
#include "voice_client_state.h"
#include "voice_practice_state.h"
#include <cstdio>
#include <cstdlib>
using namespace neptype::voice;
#define CHECK(x) do { if (!(x)) { std::fprintf(stderr, "%s:%d: %s\n", __FILE__, __LINE__, #x); std::exit(1); } } while (0)

static Token token(std::uint8_t n) { Token t{}; t[0] = n; return t; }
static Message state(std::uint8_t t, State s, Reason r = Reason::none) { Message m; m.type = Type::state; m.token = token(t); m.state = s; m.reason = r; return m; }
static Message phrase(std::uint8_t t, std::uint32_t n, std::string text) { Message m; m.type = Type::phrase; m.token = token(t); m.phrase = n; m.text = std::move(text); return m; }
static HeldKey character(char16_t c) { return {static_cast<unsigned>(c), std::u16string(1, c)}; }

static void messages() {
    Message m; m.token = token(7); m.avoid = {-5, 2, 300000, 4}; m.choice = {1, 2, 3, 4}; m.phrase = 0x01020304; m.yes = true;
    m.kind = Kind::practice; m.state = State::finishing; m.reason = Reason::load_failed; m.code = -8; m.level = 100; m.text = "म आज";
    for (int type = 1; type <= static_cast<int>(Type::phrase); ++type) {
        m.type = static_cast<Type>(type);
        const auto bytes = encode(m);
        const auto back = decode(bytes);
        CHECK(back && back->type == m.type && encode(*back) == bytes);
        // Every shortened or lengthened form is refused; only a phrase's own text may vary, and then
        // the stated length no longer fits.
        for (std::size_t n = 0; n < bytes.size(); ++n) CHECK(!decode(bytes.substr(0, n)));
        CHECK(!decode(bytes + "x"));
    }
    m.type = Type::start;
    auto bytes = encode(m);
    CHECK(bytes.size() == 8 + 16 + 1 + 16 && bytes[0] == 1 && bytes[2] == 2);
    CHECK(decode(bytes)->avoid == m.avoid);
    CHECK(!decode(encode(m, 2)) && version_of(encode(m, 2)) == 2 && version_of("x") == 0);
    bytes[24] = 2; CHECK(!decode(bytes)); // no such kind
    m.type = Type::state; bytes = encode(m); bytes[24] = static_cast<char>(kLastState + 1); CHECK(!decode(bytes));
    m.type = Type::level; m.level = 101; CHECK(!decode(encode(m)));
    CHECK(!decode(std::string(kMessageLimit + 1, 'x')));

    // The bytes themselves. 32-bit apps talk to the 64-bit helper, and both builds run this test.
    Message g; g.token = token(0xAB); g.avoid = {-1, 2, 300, 4}; g.choice = {5, 6, 7, 8}; g.phrase = 0x01020304; g.yes = true; g.state = State::ended; g.reason = Reason::load_failed; g.code = -8; g.level = 100; g.text = "म";
    const std::string who = "ab" + std::string(30, '0'), avoid = "ffffffff020000002c01000004000000", choice = "05000000060000000700000008000000";
    const char* const expected[] = {"0100010008000000", "0100020029000000", "0100030018000000", "0100040018000000", "0100050019000000", "010006003d000000", "010007000c000000", "010008001e000000", "0100090019000000", "01000a0020000000"};
    const std::string bodies[] = {"", who + "00" + avoid, who, who, who + "01", who + "0403020101" + avoid + choice, "f8ffffff", who + "0512f8ffffff", who + "64", who + "0403020101e0a4ae"};
    for (int type = 1; type <= static_cast<int>(Type::phrase); ++type) {
        g.type = static_cast<Type>(type); std::string hex;
        for (const unsigned char byte : encode(g)) { hex += "0123456789abcdef"[byte >> 4]; hex += "0123456789abcdef"[byte & 15]; }
        CHECK(hex == expected[type - 1] + bodies[type - 1]);
    }

    CHECK(valid_phrase("म अफिस जान्छु") && valid_phrase("म आज office") && valid_phrase("😀") && valid_phrase(std::string(kPhraseLimit, 'a')));
    for (const char* bad : {"", "a\nb", "a\x1b[",  "a\x7f", "\xc2\x85", "\xff", "\xe0\xa4", "\xc0\xaf", "\xed\xa0\x80"}) CHECK(!valid_phrase(bad));
    CHECK(!valid_phrase(std::string(kPhraseLimit + 1, 'a')) && !valid_phrase(std::string("a\0b", 3)));
}

static ClientState listening() {
    ClientState c; c.begin(token(1), {}, 0, 0);
    CHECK(c.take_messages().size() == 1);
    c.received(state(1, State::listening), 10);
    CHECK(c.stage() == ClientState::Stage::listening);
    return c;
}
// With a transcript choice on screen and no dictation, Escape is for the choice.
static void r_escape(ClientState& c) {
    const auto r = c.key(Press::escape, false, true); CHECK(r.consumed && !r.choose && !c.active() && c.take_messages().empty());
}
static void client_keys() {
    ClientState c;
    // Idle: only the shortcut, and a choice on screen.
    CHECK(!c.key(Press::character, false, false).consumed && !c.key(Press::escape, false, false).consumed);
    CHECK(c.key(Press::choice, false, true).choose && !c.key(Press::choice, false, false).consumed);
    r_escape(c);
    auto r = c.key(Press::shortcut, false, false); CHECK(r.consumed && r.start);
    r = c.key(Press::shortcut, true, false); CHECK(r.consumed && !r.start);

    // Before it listens any key gives up, and the app gets that key.
    c.begin(token(1), {}, 0, 0); c.take_messages();
    CHECK(!c.key(Press::character, false, false, character(u'a')).consumed && !c.active() && c.take_closed());
    auto out = c.take_messages(); CHECK(out.size() == 1 && out[0].type == Type::cancel);

    // The question: Enter turns it on, Escape does not.
    c.begin(token(1), {}, 0, 0); c.take_messages(); c.received(state(1, State::asking), 1);
    CHECK(c.key(Press::enter, false, false).consumed); out = c.take_messages(); CHECK(out.size() == 1 && out[0].type == Type::answer && out[0].yes);
    CHECK(c.key(Press::enter, true, false).consumed && c.take_messages().empty()); // still held down
    CHECK(c.key(Press::escape, false, false).consumed && !c.active());
    // Enter still held down when it already listens.
    c.begin(token(1), {}, 0, 0); c.received(state(1, State::asking), 1); c.key(Press::enter, false, false); c.received(state(1, State::listening), 2);
    CHECK(c.swallowing() && c.key(Press::enter, true, false).consumed && c.stage() == ClientState::Stage::listening); c.cancel(); c.take_messages();

    // Where the app gets the shortcut, as in a password field, it gets the repeats too.
    c = ClientState(); CHECK(c.key(Press::shortcut, false, false).start); c.passed_on();
    r = c.key(Press::shortcut, true, false); CHECK(!r.consumed && !r.start && !c.swallowing());

    // Pressing again stops; the key held down does nothing more.
    c = listening();
    CHECK(c.key(Press::shortcut, false, false).consumed); out = c.take_messages(); CHECK(out.size() == 1 && out[0].type == Type::stop);
    CHECK(c.stage() == ClientState::Stage::finishing && c.key(Press::shortcut, true, false).consumed && c.take_messages().empty());

    // The other form of the last phrase is chosen while it listens, and it goes on listening.
    c = listening(); r = c.key(Press::choice, false, true); CHECK(r.consumed && r.choose && c.stage() == ClientState::Stage::listening && c.take_messages().empty());

    // A key that is not a character stops it and reaches the app.
    c = listening(); CHECK(!c.key(Press::other, false, false).consumed && c.take_messages()[0].type == Type::stop);

    // Escape: nothing more of this dictation goes in.
    c = listening(); c.received(phrase(1, 1, "म"), 20);
    CHECK(c.key(Press::escape, false, false).consumed && !c.active() && !c.next_phrase() && c.take_messages()[0].type == Type::cancel);
}
static void client_held() {
    // Characters typed while the last phrase is written go in after it, in order.
    auto c = listening();
    CHECK(c.key(Press::character, false, false, character(u'j'), 100).consumed && c.take_messages()[0].type == Type::stop);
    CHECK(c.key(Press::character, false, false, character(u'a'), 110).consumed && c.key(Press::character, false, false, character(u'x'), 110).consumed);
    CHECK(c.key(Press::backspace, false, false).consumed && !c.release_due());
    c.received(phrase(1, 1, "म"), 200);
    auto p = c.next_phrase(); CHECK(p && p->number == 1 && !c.next_phrase() && c.expects(1));
    c.received(state(1, State::ended, Reason::stopped), 210);
    CHECK(c.active() && !c.release_due()); // the phrase first
    c.inserted(1, true); CHECK(!c.active() && c.release_due());
    auto keys = c.take_held(); CHECK(keys.size() == 2 && keys[0].text == u"j" && keys[1].text == u"a" && !c.moved());

    // Enter cannot wait: what was typed goes in, then Enter.
    c = listening(); c.key(Press::character, false, false, character(u'a'), 0);
    auto r = c.key(Press::enter, false, false); CHECK(!r.consumed && r.enter_held && !c.active() && c.take_closed() && c.take_held().size() == 1);

    // Escape does not throw away what was typed.
    c = listening(); c.key(Press::character, false, false, character(u'a'), 0); c.key(Press::escape, false, false); CHECK(c.release_due());

    // The caret went elsewhere: plain letters.
    c = listening(); c.key(Press::character, false, false, character(u'a'), 0); c.leave(true); CHECK(c.release_due() && c.moved());

    // Neither time nor number grows without end.
    c = listening(); c.key(Press::character, false, false, character(u'a'), 100); c.received(phrase(1, 1, "म"), 100);
    c.tick(100 + ClientState::kHeldLimit - 1); CHECK(c.active()); c.tick(100 + ClientState::kHeldLimit); CHECK(!c.active() && c.release_due());
    c = listening(); for (std::size_t i = 0; i < ClientState::kHeldCount; ++i) c.key(Press::character, true, false, character(u'a'), 0);
    CHECK(!c.active() && c.take_held().size() == ClientState::kHeldCount);
}
static void client_held_release() {
    // Nothing was heard, or the phrase could not go in: what was typed goes in all the same.
    auto c = listening(); c.key(Press::character, false, false, character(u'k'), 20);
    c.received(state(1, State::ended, Reason::nothing_heard), 30); CHECK(!c.active() && c.release_due() && !c.moved() && c.take_held()[0].text == u"k");
    c = listening(); c.key(Press::character, false, false, character(u'm'), 20); c.key(Press::character, false, false, character(u'a'), 21);
    c.received(phrase(1, 1, "म"), 30); CHECK(c.next_phrase() && !c.release_due());
    c.inserted(1, false); CHECK(!c.active() && c.release_due() && c.take_held().size() == 2);

    // Space, comma, AltGr and a dead key keep their places. No message tells the helper any of it.
    c = listening(); std::vector<Message> sent;
    const auto type = [&](char16_t text, bool direct = false) { auto k = character(text); k.direct = direct; CHECK(c.key(Press::character, false, false, k, 20).consumed); };
    type(u'o'); type(u'k'); type(u','); type(u' '); type(u'@', true);
    CHECK(c.key(Press::character, false, false, {0xDD, u"", true}, 20).consumed); // the dead key itself
    type(u'é', true); type(u'q');
    c.received(phrase(1, 1, "म"), 30); c.next_phrase(); c.inserted(1, true); c.received(state(1, State::ended, Reason::stopped), 40);
    for (auto& m : c.take_messages()) sent.push_back(std::move(m));
    std::u16string all; std::string direct;
    for (const auto& k : c.take_held()) { all += k.text; direct += k.direct ? '1' : '0'; }
    CHECK(all == u"ok, @éq" && direct == "0000110");
    CHECK(sent.size() == 2 && sent[0].type == Type::stop && sent[1].type == Type::result);
    for (const auto& m : sent) CHECK(m.text.empty() && encode(m).size() == (m.type == Type::stop ? 24u : 61u) && decode(encode(m))->code == 0);
}
static void client_phrases() {
    auto c = listening();
    c.received(phrase(2, 1, "अर्को"), 20); CHECK(!c.next_phrase()); // another dictation's
    c.received(phrase(1, 1, "एक"), 20); c.received(phrase(1, 2, "दुई"), 21);
    auto p = c.next_phrase(); CHECK(p->text == "एक" && !c.next_phrase());
    CHECK(!ClientState::too_late(*p, 20 + ClientState::kInsertLimit) && ClientState::too_late(*p, 21 + ClientState::kInsertLimit));
    c.inserted(2, true); CHECK(c.expects(1)); // not its turn
    c.inserted(1, true, {1, 2, 3, 4}); auto out = c.take_messages(); CHECK(out.size() == 1 && out[0].type == Type::result && out[0].yes && out[0].avoid.right == 3);
    CHECK(c.next_phrase()->number == 2);
    // The app did not take it: the helper hears it and nothing more goes in.
    c.inserted(2, false); out = c.take_messages(); CHECK(out.size() == 1 && !out[0].yes && !c.active() && c.take_closed());

    c = listening(); c.received(phrase(1, 2, "दुई"), 20); CHECK(!c.active() && c.take_note() == Note::unavailable);
    c = listening(); c.received(phrase(1, 1, "a\nb"), 20); CHECK(!c.active());

    // Connection trouble.
    c.begin(token(1), {}, 0, 0); c.disconnected(); CHECK(c.take_note() == Note::unavailable);
    c.begin(token(1), {}, 0, 0); c.disconnected(Note::restart); CHECK(c.take_note() == Note::restart);
    c = listening(); c.disconnected(); CHECK(c.take_note() == Note::stopped);
    c.begin(token(1), {}, 0, 0); c.tick(ClientState::kAnswerLimit); CHECK(!c.active() && c.take_note() == Note::unavailable);
    c = listening(); c.key(Press::shortcut, false, false); c.tick(10 + ClientState::kSilentHelperLimit); CHECK(!c.active() && c.take_note() == Note::stopped);
}
static void practice() {
    PracticeState p; Message ready; ready.type = Type::ready;
    CHECK(p.press(token(1), {}, 0) && p.screen() == Practice::getting_ready);
    auto out = p.take_messages(); CHECK(out.size() == 1 && out[0].kind == Kind::practice);
    p.received(ready); p.received(state(1, State::listening)); CHECK(p.screen() == Practice::listening);
    Message level; level.type = Type::level; level.token = token(1); level.level = 40; p.received(level); CHECK(p.level() == 40);
    CHECK(!p.press(token(2), {}, 1) && p.take_messages()[0].type == Type::stop);
    p.received(state(1, State::finishing)); CHECK(p.screen() == Practice::writing);
    p.received(phrase(1, 1, "म आज office जान्छु")); CHECK(p.screen() == Practice::success && p.heard() == "म आज office जान्छु" && p.take_closed());
    p.leave(); CHECK(p.screen() == Practice::start && p.heard().empty());

    const auto ended = [&](Reason r) { p = {}; p.press(token(1), {}, 0); p.received(ready); p.received(state(1, State::ended, r)); return p.screen(); };
    CHECK(ended(Reason::nothing_heard) == Practice::nothing_heard && ended(Reason::silence) == Practice::nothing_heard);
    CHECK(ended(Reason::access_off) == Practice::microphone_off); p.returned(); CHECK(p.screen() == Practice::start);
    CHECK(ended(Reason::load_failed) == Practice::unavailable && !p.press(token(1), {}, 0));
    CHECK(ended(Reason::no_microphone) == Practice::failed && p.cause() == Reason::no_microphone);
    CHECK(ended(Reason::session_locked) == Practice::start);

    p = {}; p.press(token(1), {}, 0); p.tick(PracticeState::kAnswerLimit); CHECK(p.screen() == Practice::unavailable);
    p = {}; p.press(token(1), {}, 0); p.received(ready); p.tick(PracticeState::kAnswerLimit); CHECK(p.busy()); p.tick(PracticeState::kLoadLimit); CHECK(p.screen() == Practice::unavailable);
    p = {}; p.press(token(1), {}, 0); p.disconnected(false); CHECK(p.screen() == Practice::unavailable);
    p = {}; p.press(token(1), {}, 0); p.received(ready); p.received(state(1, State::listening)); p.disconnected(false); CHECK(p.screen() == Practice::failed);
    p = {}; p.press(token(1), {}, 0); p.take_messages(); p.leave(); CHECK(p.take_messages()[0].type == Type::cancel && p.take_closed());
    // Leaving while it listens or writes, and what still comes from that try afterwards.
    for (const bool writing : {false, true}) {
        p = {}; p.press(token(1), {}, 0); p.received(ready); p.received(state(1, State::listening)); if (writing) p.received(state(1, State::finishing));
        CHECK(p.screen() == (writing ? Practice::writing : Practice::listening)); p.take_messages(); p.leave();
        const auto last = p.take_messages(); CHECK(last.size() == 1 && last[0].type == Type::cancel && last[0].token == token(1) && p.take_closed() && p.screen() == Practice::start);
        p.received(phrase(1, 1, "म")); CHECK(p.screen() == Practice::start && p.heard().empty());
        p.press(token(2), {}, 0); p.received(ready); p.received(state(2, State::listening));
        p.received(phrase(1, 1, "म")); p.received(state(1, State::ended, Reason::nothing_heard)); level.token = token(1); level.level = 90; p.received(level);
        CHECK(p.screen() == Practice::listening && p.heard().empty() && p.level() == 0);
    }
    for (const auto reason : {Reason::cancelled, Reason::switched_off, Reason::replaced}) CHECK(ended(reason) == Practice::start && p.take_closed());
    ready.code = -8; p = {}; p.press(token(1), {}, 0); p.received(ready); CHECK(p.screen() == Practice::unavailable);
}
int main() { messages(); client_keys(); client_held(); client_held_release(); client_phrases(); practice(); std::puts("voice state tests passed"); }
