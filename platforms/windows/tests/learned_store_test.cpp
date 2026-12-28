// The learned word choices store of the Windows keyboard and typing pad. A stub engine
// checks what the store asks and keeps; pass the shared engine library to also check,
// with the real rule, that two stores sharing one text keep both picks.
#include "../../../shared/cpp/engine.hpp"
#include "learned_store.h"
#include <cassert>
#include <iostream>
#include <vector>

using namespace neptype;
namespace {
struct StubEngine {
    std::vector<std::string> asked;
    bool newer = false;
    std::optional<std::string> learned_pick(const std::string& table, const std::string& roman, const std::string& value,
                                            int32_t mode, bool picked, int64_t now) {
        asked.push_back(roman + "=" + value + "/" + std::to_string(mode) + (picked ? "/pick/" : "/use/") + std::to_string(now));
        if (newer) return std::nullopt;
        return table + "+" + roman;
    }
    std::optional<std::string> learned_import(const std::string& table, const std::string& saved, const std::string&, int64_t) {
        asked.push_back("import " + saved);
        if (newer) return std::nullopt;
        return table + "+imported";
    }
    std::optional<std::string> learned_preferences(const std::string& table) {
        if (newer) return std::nullopt;
        return table.find("pani") == std::string::npos ? "{}" : "{\"bus\":\"bus\",\"pani\":\"पा\\\"नी\"}";
    }
};
}
int main(int argc, char** argv) {
    {
        std::string text; int writes = 0;
        StubEngine engine;
        LearnedStore<StubEngine> store(engine, [&] { return text; }, [&](const std::string& value) { text = value; ++writes; return true; },
                                       [] { return int64_t{1800000000}; });
        // Nothing stored: nothing asked of the engine, nothing written.
        assert(store.reload() == "{}" && engine.asked.empty() && writes == 0);
        store.use("ghar", "घर", 0);
        store.pick("ghar", "ghar", 0, true); // the keyboard: the word as typed, nothing learned
        assert(engine.asked.empty() && writes == 0);
        store.pick("pani", "पानी", 2);
        assert(engine.asked.back() == "pani=पानी/2/pick/1800000000" && text == "+pani" && writes == 1);
        // The word the engine put first is read from its preferences, escapes included.
        assert(store.learned("PANI") == std::optional<std::string>("पा\"नी") && store.learned("bus") == std::optional<std::string>("bus"));
        assert(!store.learned("ghar") && !store.learned("pa") && !store.learned("") && !store.learned("pa,ni") && store.learned("(pani,"));
        // A use reaches the engine only for a spelling with a learned word, marks around it or not.
        const auto before = engine.asked.size();
        store.use("ghar", "घर", 0);
        assert(engine.asked.size() == before);
        store.use("(pani,", "(पानी,", 0);
        assert(engine.asked.back() == "(pani,=(पानी,/0/use/1800000000");
        store.use("Bus", "Bus", 0);
        assert(engine.asked.back() == "Bus=Bus/0/use/1800000000");
        store.pick("bus", "bus", 0, true);
        assert(engine.asked.back() == "bus=bus/0/pick/1800000000");
        // Earlier spellings count as handed over only once the table is stored.
        assert(store.import("{\"ghar\":\"घर\"}") && engine.asked.back() == "import {\"ghar\":\"घर\"}" && text.find("+imported") != std::string::npos);
        // A table from a newer version is left as it is.
        engine.newer = true;
        const auto kept = text; const auto written = writes;
        store.pick("pani", "पानी", 0);
        assert(!store.import("{\"ghar\":\"घर\"}") && text == kept && writes == written && store.preferences() == "{}");
        engine.newer = false;
        // A failed write keeps the earlier spellings for another try and learns nothing.
        LearnedStore<StubEngine> failing(engine, [&] { return text; }, [](const std::string&) { return false; });
        assert(!failing.import("{\"ghar\":\"घर\"}"));
        store.reset();
        assert(text.empty() && store.preferences() == "{}");
    }
    if (argc > 1) {
        Engine engine(argv[1], argc > 2 ? argv[2] : "");
        std::string text; // what the registry value holds for every app
        const auto read = [&] { return text; };
        const auto write = [&](const std::string& value) { text = value; return true; };
        LearnedStore<Engine> notepad(engine, read, write), wordpad(engine, read, write);
        assert(notepad.reload() == "{}" && wordpad.reload() == "{}");
        const auto choices = engine.candidates("pani", 0);
        assert(choices.size() > 1);
        const auto& own = choices[0]; const auto& other = choices[1];
        // The word as typed, with nothing learned, stores nothing. Nor does the engine's own first word.
        notepad.pick("pani", "pani", 0, true);
        notepad.use("pani", own, 0);
        assert(text.empty());
        notepad.pick("pani", own, 0, true);
        assert(text.find("pani") == std::string::npos && notepad.preferences() == "{}");
        // One pick in each app: neither copy saw the other's, and both count.
        notepad.pick("pani", other, 0, true);
        assert(!notepad.learned("pani"));
        wordpad.pick("pani", other, 0, true);
        assert(wordpad.learned("pani") == std::optional<std::string>(other));
        // The first app learns of it on focus, and the engine then writes that word first.
        engine.set_preferences(notepad.reload());
        assert(notepad.learned("pani") == std::optional<std::string>(other));
        assert(engine.document("pani", 0, 4).output == other);
        // One stray pick of the engine's word keeps the learned one; a second brings it back.
        notepad.pick("pani", own, 0, true);
        assert(notepad.learned("pani") == std::optional<std::string>(other));
        wordpad.pick("pani", own, 0, true);
        engine.set_preferences(wordpad.preferences());
        engine.document("", 0, 0); // a word already written keeps its spelling; type it anew
        assert(wordpad.learned("pani") != std::optional<std::string>(other) && engine.document("pani", 0, 4).output == own);
        // A word with a capital inside is learned apart from the same letters without it, and
        // the word as typed counts against it.
        notepad.pick("guNa", "गुना", 0, true); notepad.pick("guNa", "गुना", 0, true);
        assert(notepad.learned("guNa") == std::optional<std::string>("गुना") && notepad.learned("(GuNa)") && !notepad.learned("guna"));
        for (int i = 0; i < 4; ++i) notepad.pick("guNa", "guNa", 0, true);
        assert(notepad.learned("guNa") != std::optional<std::string>("गुना"));
        // A table saved by a newer version is never overwritten.
        text = "{\"v\":2,\"spellings\":{}}";
        notepad.pick("pani", other, 0, true); notepad.pick("pani", other, 0, true);
        assert(text == "{\"v\":2,\"spellings\":{}}" && notepad.reload() == "{}");
        std::cout << "PASS: learned store with the shared engine\n";
    }
    std::cout << "PASS: learned store\n";
}
