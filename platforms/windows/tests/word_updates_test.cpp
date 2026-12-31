// Word updates: when the pad looks, what counts as done, and one check at a time. Pass an engine that
// accepts the test key, files of revision 900001 and 900002 signed with it, and an empty folder, to also check the
// real engine calls and the pad's worker (shared/tests/words.py makes them). The Windows parts, the download
// and the folder's permissions, are in words_windows_test.cpp.
#include "word_updates.h"
#include "pad_document_worker.hpp"
#include <cassert>
#include <condition_variable>
#include <fstream>
#include <iostream>
#include <iterator>
#include <map>
#include <thread>
#include <vector>

using namespace neptype::word_updates;
namespace {
constexpr std::int64_t kNow = 1'800'000'000, kMinute = 60;

struct Fake {
    std::int64_t now = kNow;
    Times times;
    std::map<std::string, std::string> server{{"latest.json", "7"}, {"words-7.txt", "file"}};
    std::vector<std::string> asked;
    std::string saved;
    std::int32_t answer = 0; // of the engine's save
    bool loads = true;
    int engines = 0, open = 0;
    std::function<void()> meanwhile;
    Checker checker{parts()};

    struct Engine final : Calls {
        Fake& fake;
        explicit Engine(Fake& owner) : fake(owner) { ++fake.engines; ++fake.open; }
        ~Engine() override { --fake.open; }
        std::uint32_t compatibility() override { return 3; }
        std::int64_t wanted(const std::string& latest) override { return latest == "unreadable" ? -1 : std::stoll(latest); }
        std::int32_t save(const std::string& file) override { if (fake.answer == 0) fake.saved = file; return fake.answer; }
    };
    Parts parts() {
        return {"https://words.test", [this] { return now; }, [this] { return times; },
                [this](bool succeeded, std::int64_t at) { (succeeded ? times.succeeded : times.failed) = at; },
                [this]() -> std::unique_ptr<Calls> { if (!loads) throw std::runtime_error("no engine"); return std::make_unique<Engine>(*this); },
                [this](const std::string& address, std::size_t limit, Parts::Deadline) -> std::optional<std::string> {
                    asked.push_back(address);
                    if (meanwhile) meanwhile();
                    const std::string folder = "https://words.test/updates/words/v3/";
                    assert(address.compare(0, folder.size(), folder) == 0);
                    const auto name = address.substr(folder.size());
                    assert(limit == (name == "latest.json" ? kMostLatestBytes : kMostBytes));
                    const auto found = server.find(name);
                    return found == server.end() ? std::nullopt : std::optional<std::string>(found->second);
                }};
    }
    // What a check that is due comes to, and that the time of only that outcome is kept.
    Result result() {
        const Times before = times;
        const auto outcome = checker.check();
        assert(open == 0); // the library is let go before the pad hears of new words
        const bool failed = outcome.result == Result::failed;
        assert((failed ? times.failed : times.succeeded) == now);
        assert((failed ? times.succeeded : times.failed) == (failed ? before.succeeded : before.failed));
        assert(outcome.revision == (outcome.result == Result::saved ? 7 : 0));
        return outcome.result;
    }
};

void when() {
    const auto at = [](std::optional<std::int64_t> succeeded, std::optional<std::int64_t> failed) {
        Fake fake; fake.times = {succeeded, failed};
        const bool is_due = fake.checker.due();
        assert((fake.checker.check().result != Result::not_due) == is_due);
        assert(is_due || (fake.asked.empty() && fake.engines == 0));
        return is_due;
    };
    const auto never = std::nullopt;
    assert(at(never, never));
    assert(!at(kNow, never) && !at(kNow - 23 * kHour, never) && !at(kNow - 24 * kHour + 1, never) && at(kNow - 24 * kHour, never));
    assert(!at(never, kNow) && !at(never, kNow - 59 * kMinute) && at(never, kNow - 60 * kMinute));
    assert(!at(kNow - 30 * kHour, kNow - 59 * kMinute) && !at(kNow - 23 * kHour, kNow - 2 * kHour));
    // Times from a clock that was wrong: each is left out by itself.
    assert(at(kNow + 1, never) && at(never, kNow + 1) && at(kNow + kDay, kNow + kDay));
    assert(!at(kNow - 3 * kHour, kNow + 1) && !at(kNow + 1, kNow - 59 * kMinute));
    assert(at(-1, never) && at(INT64_MIN, INT64_MAX)); // damaged values
}

void outcomes() {
    { Fake f; assert(f.result() == Result::saved && f.saved == "file" && f.asked.size() == 2); }
    { Fake f; f.server["latest.json"] = "0"; assert(f.result() == Result::nothing_new && f.asked.size() == 1); }
    { Fake f; f.server["latest.json"] = "unreadable"; assert(f.result() == Result::failed && f.asked.size() == 1); }
    { Fake f; f.server.erase("latest.json"); assert(f.result() == Result::failed && f.asked.size() == 1); }
    { Fake f; f.server.erase("words-7.txt"); assert(f.result() == Result::failed && f.saved.empty()); }
    for (int answer : {1, 2, 3}) { // refused, not newer, not written
        Fake f; f.answer = answer; assert(f.result() == Result::failed && f.saved.empty());
    }
    { Fake f; f.loads = false; assert(f.result() == Result::failed && f.asked.empty()); }
    { Fake f; f.meanwhile = [] { throw std::runtime_error("network"); }; assert(f.result() == Result::failed); }
}

void two_at_once() {
    Fake f;
    std::mutex mutex; std::condition_variable changed; bool asking = false, go = false;
    f.meanwhile = [&] {
        std::unique_lock<std::mutex> lock(mutex);
        asking = true; changed.notify_all();
        changed.wait(lock, [&] { return go; });
    };
    std::thread first([&] { assert(f.checker.check().result == Result::saved); });
    { std::unique_lock<std::mutex> lock(mutex); changed.wait(lock, [&] { return asking; }); }
    assert(f.checker.check().result == Result::busy); // at once, while the first still waits
    { std::lock_guard<std::mutex> lock(mutex); go = true; changed.notify_all(); }
    first.join();
    assert(f.asked.size() == 2 && f.engines == 1);
    assert(f.checker.check().result == Result::not_due); // and it can be asked again
}

std::string read(const char* path) {
    std::ifstream file(path, std::ios::binary);
    return std::string(std::istreambuf_iterator<char>(file), {});
}
// The pad's worker once its engine and digits default are ready.
struct Pad {
    std::mutex mutex; std::condition_variable ready; std::optional<std::string> output;
    std::string table; // the learned words
    neptype::PadDocumentWorker worker;
    Pad(const std::string& library, const std::string& folder)
        : worker(library, "", [this](std::uint64_t, neptype::Document document, bool) {
              std::lock_guard<std::mutex> lock(mutex); output = document.output; ready.notify_all();
          }, {[this] { return table; }, [this](const std::string& next) { table = next; return true; }, {}, {}}, folder) {}
    std::string write(const std::string& source) {
        std::unique_lock<std::mutex> lock(mutex); output.reset();
        worker.submit(1, source, neptype::kNepaliEn, static_cast<std::int32_t>(source.size()));
        assert(ready.wait_for(lock, std::chrono::seconds(60), [&] { return output.has_value(); }));
        return *output;
    }
};

void real_engine(const std::string& library, const char* first, const char* second, const std::string& folder) {
    Fake f;
    auto parts = f.parts();
    int prepared = 0;
    parts.engine = [&] { return std::make_unique<EngineCalls>(library, folder, [&] { ++prepared; }); };
    std::map<std::string, std::string> server{{"latest.json", R"({"revision":900001})"}, {"words-900001.txt", read(first)}, {"words-900002.txt", read(second)}};
    parts.fetch = [&](const std::string& address, std::size_t, Parts::Deadline) -> std::optional<std::string> {
        assert(address.find("/updates/words/v1/") != std::string::npos);
        return server.at(address.substr(address.rfind('/') + 1));
    };
    Checker checker(parts);
    auto outcome = checker.check();
    assert(outcome.result == Result::saved && outcome.revision == 900001 && prepared == 1);
    f.now += kDay; assert(checker.check().result == Result::nothing_new && prepared == 1);
    {
        Pad pad(library, folder);
        assert(pad.write("qwxqz") == "नेप्टाइप" && pad.worker.words_revision() == 900001);
        // A newer file saved meanwhile changes nothing here.
        server["latest.json"] = R"({"revision":900002})"; f.now += kDay;
        outcome = checker.check();
        assert(outcome.result == Result::saved && outcome.revision == 900002 && prepared == 2);
        assert(pad.write("qwxqz") == "नेप्टाइप" && pad.worker.words_revision() == 900001);
        // Damage on the way is refused.
        server["words-900003.txt"] = read(second) + "x"; server["latest.json"] = R"({"revision":900003})"; f.now += kDay;
        assert(checker.check().result == Result::failed);
    }
    for (const auto& bad : {std::string(), std::string("words")}) {
        try { EngineCalls calls(bad.empty() ? library : bad, bad); assert(false); } catch (const std::runtime_error&) {}
    }
}
// A word chosen right before the pad lets its worker go is learned all the same.
void last_pick(const std::string& library) {
    std::string table;
    {
        neptype::PadDocumentWorker worker(library, "", [](std::uint64_t, neptype::Document, bool) {},
                                          {[&] { return table; }, [&](const std::string& next) { table = next; return true; }, {}, {}});
        worker.picked("pani", "पानी", neptype::kNepaliEn);
    }
    assert(table.find("pani") != std::string::npos);
}
}

int main(int argc, char** argv) {
    when(); outcomes(); two_at_once();
    if (argc == 5) { real_engine(argv[1], argv[2], argv[3], argv[4]); last_pick(argv[1]); }
    std::cout << "word updates: all checks passed" << (argc == 5 ? ", with the engine" : "") << "\n";
}
