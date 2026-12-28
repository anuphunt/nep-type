#include "keyboard_session.h"
#include "keyboard_engine.h"
#include <cassert>
#include <chrono>
#include <iostream>

using namespace neptype;
static void type(CandidateAdapter& adapter, const std::u16string& text) {
    for (auto ch : text) {
        auto intent = adapter.composition().character(ch);
        assert(intent.kind == Kind::Mark && adapter.composition().acknowledge(intent.generation, true));
    }
}
int main(int argc, char** argv) {
    assert(keyboard_utf16("\xF0\x9F\x98\x80") == u"😀");
    for (const auto& bad : {std::string("\xC0\xAF"), std::string("\xED\xA0\x80"), std::string("\xF4\x90\x80\x80"), std::string("\xE0\xA4")}) {
        bool rejected = false;
        try { keyboard_utf16(bad); } catch (...) { rejected = true; }
        assert(rejected);
    }
    // A mark typed right after a pick takes the place of the space it wrote.
    assert(takes_space(u'.') && takes_space(u',') && takes_space(u'?') && takes_space(u'!'));
    assert(takes_space(u';') && takes_space(u':') && takes_space(u')') && takes_space(u'\u0964'));
    assert(!takes_space(u'a') && !takes_space(u' ') && !takes_space(u'('));
    auto mark = mark_after_space(true, u'.'); assert(mark && *mark == std::u16string(u"."));
    mark = mark_after_space(true, u'\u0964'); assert(mark && *mark == std::u16string(u"\u0964"));
    mark = mark_after_space(true, u')'); assert(mark && *mark == std::u16string(u")"));
    assert(!mark_after_space(false, u'.') && !mark_after_space(true, u' '));
    // A pick writes its space only at the end of a line: `ram| shyam` keeps one space.
    assert(pick_writes_space(false) && !pick_writes_space(true));
    // Only a plain Space is the one the pick already wrote; Ctrl+Space is not swallowed.
    assert(space_already_written(true, true, false));
    assert(!space_already_written(true, true, true) && !space_already_written(false, true, false) && !space_already_written(true, false, false));
    // After a failed edit the rest of the word goes in as typed; the next word converts again.
    assert(!resumes_after_failure(u'a') && !resumes_after_failure(u'Z') && !resumes_after_failure(u'7'));
    assert(resumes_after_failure(u' ') && resumes_after_failure(u'.') && resumes_after_failure(u','));
    assert(resumes_after_failure(0)); // Enter, Tab, arrows, Backspace and shortcuts type no text here
    // The pick's space is the one before the caret only while nothing moved.
    const AutomaticSpace written{u"ma राम ", u""};
    assert(written.at(u"ma राम ", u""));
    // A click into `hello |world`: the space before the caret is the user's own.
    assert(!written.at(u"hello ", u"world"));
    assert(!written.at(u"ma राम ", u"x") && !written.at(u"ma राम", u""));
    const AutomaticSpace empty{u"", u""}, unspaced{u"ram", u""};
    assert(!empty.at(u"", u"") && !unspaced.at(u"ram", u""));
    // A pick at the end of the word writes one space, in the same commit.
    CandidateAdapter picked(2);
    KeyboardSession choosing(picked, [](const std::u16string& word, int mode) {
        return word == u"pani" && mode == 0 ? std::vector<std::u16string>{u"पनि", u"पानी"} : std::vector<std::u16string>{};
    });
    type(picked, u"pani"); assert(choosing.refresh(0));
    auto pick = choosing.choose(2, true);
    assert(pick.kind == Kind::Commit && pick.text == u"पानी " && !pick.forward_after_commit);
    assert(picked.composition().acknowledge(pick.generation, true));
    type(picked, u"pani"); assert(choosing.refresh(0));
    auto kept = choosing.choose(1, false);
    assert(kept.text == u"पनि" && picked.composition().acknowledge(kept.generation, true));
    // A picked word is finished by punctuation; a pick of the typed text stays in its token.
    assert(finishes_pick(u'.') && finishes_pick(u',') && finishes_pick(u')') && !finishes_pick(u'a') && !finishes_pick(0));
    CandidateAdapter marks(3);
    KeyboardSession marking(marks, [](const std::u16string& word, int) {
        return word[0] == u'1' ? std::vector<std::u16string>{u"१०", word} : std::vector<std::u16string>{u"पनि", u"पानी"};
    });
    const auto key = [&](char16_t text) {
        marking.before_key(text);
        auto intent = marks.composition().character(text);
        assert(intent.kind == Kind::Mark && marks.composition().acknowledge(intent.generation, true) && marking.refresh(0));
    };
    for (auto ch : std::u16string(u"pani")) key(ch);
    assert(!marking.picked()); marking.cycle(1); assert(marking.picked()); // पानी
    key(u's'); assert(!marking.picked() && marking.selected() == 1);       // a letter starts again
    marking.cycle(-1); assert(marking.selected() == 0 && !marking.picked()); // the typed letters
    key(u'.'); assert(marking.selected() == 0); key(u'c'); assert(marking.selected() == 1);
    marking.cycle(-1); key(u'.');
    auto literal = marking.commit(); assert(literal.text == u"panis.c.");
    assert(marks.composition().acknowledge(literal.generation, true)); marking.reset();
    for (auto ch : std::u16string(u"10")) key(ch);
    marking.cycle(-1); key(u'.'); assert(marking.selected() == 0); key(u'5');
    const auto decimals = marks.candidates(); assert(decimals[0] == u"10.5");
    marking.reset();
    CandidateAdapter adapter(1);
    KeyboardSession policy(adapter, [](const std::u16string& word, int mode) {
        assert(word == u"namaste" && mode == 0);
        return std::vector<std::u16string>{u"नमस्ते", u"नमस्कार"};
    });
    type(adapter, u"namaste"); assert(policy.refresh(0));
    auto choices = adapter.candidates(); assert(choices[0] == u"namaste" && choices[1] == u"नमस्ते");
    assert(adapter.choose(1,u"\n").kind == Kind::Block && !adapter.composition().has_pending());
    auto accept = policy.commit(true);
    assert(accept.kind == Kind::Commit && accept.text == u"नमस्ते " && !accept.forward_after_commit);
    assert(adapter.composition().acknowledge(accept.generation, true));
    type(adapter, u"namaste"); assert(policy.refresh(0));
    auto roman = policy.commit(false, false, true);
    assert(roman.text == u"namaste"); assert(adapter.composition().acknowledge(roman.generation, true));
    type(adapter, u"namaste"); assert(policy.refresh(0)); policy.cycle(1);
    auto other = policy.commit(false, true); assert(other.text == u"नमस्कार" && other.forward_after_commit);
    assert(adapter.composition().acknowledge(other.generation, true));
    type(adapter, u"namaste"); assert(policy.refresh(0));
    auto back = adapter.composition().backspace(); assert(adapter.composition().acknowledge(back.generation, true));
    assert(policy.commit().kind == Kind::Block); // choices became stale after editing
    auto interrupted = adapter.composition().interrupt();
    assert(interrupted.text == u"namast" && interrupted.forward_after_commit);
    assert(adapter.composition().acknowledge(interrupted.generation, true));
    KeyboardSession failing(adapter, [](const std::u16string&, int) -> std::vector<std::u16string> { throw 1; });
    type(adapter, u"https://neptype.com"); assert(failing.refresh(0));
    auto preserved = failing.commit(true); assert(preserved.text == u"https://neptype.com ");
    assert(adapter.composition().acknowledge(preserved.generation, true));
    KeyboardSession malformed(adapter, [](const std::u16string&, int) { return std::vector<std::u16string>{u"bad\ntext"}; });
    type(adapter,u"safe"); assert(malformed.refresh(0)); assert(malformed.commit().text == u"safe");
    if (argc > 1) {
        Engine engine(argv[1], "");
        CandidateAdapter real(2);
        KeyboardSession live(real, [&](const std::u16string& word, int mode) { return keyboard_candidates(engine, word, mode); });
        const auto begin = std::chrono::steady_clock::now();
        for (int i = 0; i < 100; ++i) {
            type(real,u"namaste"); assert(live.refresh(0));
            auto commit = live.commit(true); assert(commit.text == u"नमस्ते ");
            assert(real.composition().acknowledge(commit.generation,true));
        }
        for (const auto& word : {u"https://neptype.com", u"name@example.com", u"123.45"}) {
            type(real,word); assert(live.refresh(0)); auto commit=live.commit(true);
            assert(commit.text == std::u16string(word)+u" ");
            assert(real.composition().acknowledge(commit.generation,true));
        }
        // A full stop on its own: the purnabiram first, the full stop next, Esc as typed.
        for (int mode : {0, 2}) {
            const auto stop = [&] { type(real, u"."); assert(live.refresh(mode)); assert((real.candidates() == std::vector<std::u16string>{u"।", u"."}) && live.selected() == 0); };
            const auto writes = [&](const Intent& intent, const std::u16string& want) {
                assert(intent.text == want && real.composition().acknowledge(intent.generation, true)); live.reset();
            };
            stop(); writes(live.commit(true), u"। ");
            stop(); live.cycle(1); writes(live.commit(true), u". ");
            stop(); writes(live.commit(false, false, true), u".");
            for (const auto& word : {u"..", u".5"}) {
                type(real, word); assert(live.refresh(mode)); writes(live.commit(), word);
            }
        }
        // Letters typed against words already in the text.
        assert(keyboard_utf16(keyboard_utf8(u"म😀a")) == u"म😀a");
        std::map<std::u16string, std::u16string> typed{{u"मेले", u"maile"}};
        KeyboardSession editing(real, [&](const std::u16string& word, int mode) { return keyboard_candidates(engine, word, mode); },
            [&](const TouchedWord& word, const std::u16string& roman, int mode) { return keyboard_continued(engine, word, roman, mode); });
        struct Edit { std::u16string before, after, keys, want; };
        for (const auto& item : std::vector<Edit>{{u"ma mail", u"", u"e", u"मैले"}, {u"ma", u"le gare", u"i", u"मैले"}, {u"म", u"ले गरे", u"i", u"मैले"},
                                                  {u"घर", u"", u"ma", u"घरमा"}, {u"कम", u"", u"ma", u"कममा"}}) {
            auto word = keyboard_touched(engine, item.before, item.after, typed);
            assert(word && word->editable);
            auto intent = editing.correct(*word, item.keys[0]); assert(intent.kind == Kind::Mark);
            assert(real.composition().acknowledge(intent.generation, true));
            type(real, item.keys.substr(1)); assert(editing.refresh(0));
            auto commit = editing.commit(); assert(commit.text == item.want);
            assert(real.composition().acknowledge(commit.generation, true)); editing.reset();
        }
        auto known = keyboard_touched(engine, u"मेले", u"", typed); assert(known && known->roman == u"maile" && known->tail == 0);
        assert(!keyboard_touched(engine, u"ma ", u" ho", typed));
        auto email = keyboard_touched(engine, u"me@gm", u"il.com", typed); assert(email && !email->editable);
        // A full stop after a finished word.
        auto stop = keyboard_full_stop(engine, u"म घर ", 0);
        assert(stop && stop->mark() == u"।" && stop->marks[1] == u"." && stop->space == u" " && stop->typed() == u" .");
        stop = keyboard_full_stop(engine, u"घर\u00a0", 0); assert(stop && stop->mark() == u"।" && stop->typed() == u"\u00a0.");
        stop = keyboard_full_stop(engine, u"डा", 2); assert(stop && stop->mark() == u"." && stop->marks[1] == u"।" && stop->typed() == u".");
        for (const auto& before : {u"ok", u"३", u"घर।", u""}) assert(!keyboard_full_stop(engine, before, 0));
        assert(!keyboard_full_stop(engine, u"घर", 1));
        // "Space before ।": the mark brings its no-break space, is shown without it, and is found whole at the caret.
        const auto choices = [&] { return keyboard_candidates(engine, u"ghar.", 0); };
        const auto usual = choices(); assert(usual[0] == u"घर।");
        engine.set_purnabiram_space(true);
        for (const auto& before : {u"घर", u"घर ", u"घर\u00a0"}) {
            stop = keyboard_full_stop(engine, before, 0);
            assert(stop && stop->mark() == u"\u00a0।" && stop->marks[1] == u"." && (stop->labels() == std::vector<std::u16string>{u"।", u"."}));
            assert(stop->ends(u"घर\u00a0।") && !stop->ends(u"घर।") && !stop->ends(u"।") && !stop->ends(u""));
        }
        stop = keyboard_full_stop(engine, u"घर ", 0); assert(stop->typed() == u" ."); // two full stops put back what was typed
        stop = keyboard_full_stop(engine, u"डा", 2); assert(stop && stop->mark() == u"." && stop->marks[1] == u"\u00a0।");
        assert(!keyboard_full_stop(engine, u"घर", 1));
        const auto spaced = choices(); assert(spaced[0] == u"घर\u00a0।" && spaced.size() == usual.size());
        for (std::size_t i = 1; i < usual.size(); ++i) assert(spaced[i] == usual[i]);
        engine.set_purnabiram_space(false); assert(choices() == usual);
        // A dictated phrase, after a word was typed on the same engine.
        assert(engine.has_voice_text());
        auto spoken = keyboard_voice(engine, "म अफिस जान्छु", u"", u"", 0, 3);
        // At the end of the text it leaves the space the next word needs.
        assert(spoken.output == u"म office जान्छु " && spoken.heard == std::u16string(u"म अफिस जान्छु "));
        spoken = keyboard_voice(engine, "म अफिस जान्छु", u"", u"", 0, 0); assert(spoken.output == u"म अफिस जान्छु " && !spoken.heard);
        spoken = keyboard_voice(engine, "अफिस", u"\xdc00म ", u" जान्छु\xd83d", 0, 0); assert(spoken.output == u"अफिस");
        assert(keyboard_voice(engine, "घर", u"म", u"", 0, 3).output == u" घर ");
        assert(keyboard_voice(engine, "म घर जान्छु।", u"", u"", 0, 11).output == u"म घर जान्छु\u00a0। ");
        // m before aile: a new word first, then both read as one.
        auto next = keyboard_touched(engine, u"", u"aile gare", typed); assert(next && next->before.empty());
        editing.join(*next); type(real, u"m"); assert(editing.refresh(0));
        auto values = real.candidates(); auto whole = std::find(values.begin(), values.end(), u"मैले");
        assert(whole != values.end());
        const auto at = static_cast<std::size_t>(whole - values.begin());
        assert(editing.selected() != at && editing.joins(at) == std::u16string(u"aile") && !editing.joins(editing.selected()));
        editing.cycle(1); assert(editing.selected() == at && !editing.picked()); // joined: left as it was
        auto both = editing.choose(at); assert(both.text == u"मैले" && real.composition().acknowledge(both.generation, true)); editing.reset();
        type(real,u"hello"); assert(live.refresh(1)); assert(live.commit().text == u"hello");
        auto elapsed = std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::steady_clock::now()-begin).count();
        std::cout << "Real shared engine: 100 conversions and literal URL/email/number checks, " << elapsed << " ms\n";
    }
    std::cout << "PASS: keyboard policy, default/explicit/literal choice, boundaries, staleness and engine failure\n";
}
