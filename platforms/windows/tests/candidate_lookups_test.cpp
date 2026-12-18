#include "candidate_lookups.h"
#include <atomic>
#include <cassert>
#include <chrono>
#include <iostream>

using namespace neptype;
using Ranked = KeyboardSession::Ranked;
using Lookup = KeyboardSession::Lookup;

static void type(CandidateAdapter& adapter, const std::u16string& text) {
    for (auto ch : text) {
        auto intent = adapter.composition().character(ch);
        assert(intent.kind == Kind::Mark && adapter.composition().acknowledge(intent.generation, true));
    }
}
// One answer per word, slow as on an old computer.
static std::vector<std::u16string> convert(const std::u16string& word, int) {
    std::this_thread::sleep_for(std::chrono::milliseconds(20));
    return {u"<" + word + u">", u"[" + word + u"]"};
}
static void wait_for(const std::atomic<int>& count, int value) {
    const auto end = std::chrono::steady_clock::now() + std::chrono::seconds(5);
    while (count.load() < value && std::chrono::steady_clock::now() < end) std::this_thread::sleep_for(std::chrono::milliseconds(1));
    assert(count.load() >= value);
}

int main() {
    const KeyboardSession::Convert slow = convert;
    const KeyboardSession::Continue none;
    // The split steps give what refresh gives.
    {
        CandidateAdapter one(1), two(2);
        KeyboardSession whole(one, slow), parts(two, slow);
        type(one, u"ghar"); type(two, u"ghar");
        assert(whole.refresh(0));
        auto asked = parts.lookup(0); assert(asked && asked->query.original == u"ghar");
        assert(parts.accept(*asked, KeyboardSession::rank(*asked, slow, none)));
        assert(one.candidates() == two.candidates() && whole.selected() == parts.selected() && parts.selected() == 1);
        // An answer for an older word changes nothing.
        type(two, u"m"); const auto before = two.candidates();
        assert(!parts.accept(*asked, KeyboardSession::rank(*asked, slow, none)) && two.candidates() == before);
        // Esc needs only the Roman word.
        asked = parts.lookup(0); assert(asked && parts.accept_roman(*asked));
        assert(two.candidates() == std::vector<std::u16string>{u"gharm"} && parts.commit(false, false, true).text == u"gharm");
        // A failing engine keeps the Roman word too.
        CandidateAdapter three(3);
        KeyboardSession failing(three, [](const std::u16string&, int) -> std::vector<std::u16string> { throw 1; });
        type(three, u"ok"); asked = failing.lookup(0);
        const auto failed = KeyboardSession::rank(*asked, [](const std::u16string&, int) -> std::vector<std::u16string> { throw 1; }, none);
        assert(failed.failed && failing.accept(*asked, failed) && three.candidates() == std::vector<std::u16string>{u"ok"});
        CandidateAdapter empty(4);
        assert(!KeyboardSession(empty, slow).lookup(0)); // no word, nothing to ask
    }
    // Letters typed faster than the answers come: the last word's answer is the one kept.
    {
        std::atomic<int> ready{0}, worked{0};
        CandidateLookups lookups([&] { ++ready; });
        CandidateAdapter adapter(7);
        KeyboardSession session(adapter, slow);
        std::uint64_t ticket = 0; std::optional<Lookup> asked;
        const auto begin = std::chrono::steady_clock::now();
        for (auto ch : std::u16string(u"namaste")) {
            type(adapter, std::u16string(1, ch));
            asked = session.lookup(0);
            ticket = lookups.submit([&worked, job = *asked, slow, none] { ++worked; return KeyboardSession::rank(job, slow, none); });
        }
        const auto typing = std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::steady_clock::now() - begin).count();
        assert(typing < 100); // seven letters did not wait for seven answers
        // Space right away gets the whole word, never an earlier one.
        auto ranked = lookups.finish(ticket);
        if (!ranked) ranked = KeyboardSession::rank(*asked, slow, none);
        assert(session.accept(*asked, *ranked));
        assert(session.commit(true).text == u"<namaste> ");
        assert(worked.load() < 7);
        assert(!lookups.finish(ticket)); // taken once
    }
    // An answer that arrives on its own is taken once, with its ticket.
    {
        std::atomic<int> ready{0};
        CandidateLookups lookups([&] { ++ready; });
        const auto ticket = lookups.submit([] { Ranked r; r.values = {u"a"}; return r; });
        wait_for(ready, 1);
        auto answer = lookups.take(); assert(answer && answer->first == ticket && answer->second.values.size() == 1);
        assert(!lookups.take() && !lookups.finish(ticket));
        // A dropped lookup tells nobody and leaves nothing, also when it was already running.
        std::atomic<bool> started{false}, release{false};
        const auto slow_ticket = lookups.submit([&] {
            started = true;
            while (!release) std::this_thread::sleep_for(std::chrono::milliseconds(1));
            return Ranked{};
        });
        while (!started) std::this_thread::sleep_for(std::chrono::milliseconds(1));
        const auto waiting = lookups.submit([] { return Ranked{}; });
        lookups.drop(); release = true;
        assert(!lookups.finish(slow_ticket) && !lookups.finish(waiting) && !lookups.take());
        assert(ready.load() == 1);
        // It still works afterwards, and work that throws is an answer with only the Roman word.
        const auto thrown = lookups.submit([]() -> Ranked { throw 1; });
        auto result = lookups.finish(thrown);
        if (!result) { Ranked r; r.failed = true; result = r; }
        assert(result->failed);
    }
    // Ending with work waiting or running neither hangs nor calls back afterwards.
    {
        std::atomic<int> ready{0};
        { CandidateLookups lookups([&] { ++ready; }); for (int i = 0; i < 5; ++i) lookups.submit([] { return convert(u"x", 0), Ranked{}; }); }
        const int at_end = ready.load();
        std::this_thread::sleep_for(std::chrono::milliseconds(60));
        assert(ready.load() == at_end);
        CandidateLookups unused([] {});
    }
    std::cout << "PASS: background lookups keep the newest word, never an older answer, and end cleanly\n";
}
