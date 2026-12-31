// "Nepali digits (१२३)" for the keyboard and the pad. Pass the shared engine
// library to also check the engine's defaults, Space after a number and the pad. Pass a folder
// with a saved word update as well to check only that it is used (see shared/tests/words.py).
#include "keyboard_engine.h"
#include "nepali_digits.h"
#include "pad_document_worker.hpp"
#include <cassert>
#include <chrono>
#include <condition_variable>
#include <iostream>
#include <mutex>

using namespace neptype;
namespace {
void type(CandidateAdapter& adapter, const std::u16string& text) {
    for (auto ch : text) {
        auto intent = adapter.composition().character(ch);
        assert(intent.kind == Kind::Mark && adapter.composition().acknowledge(intent.generation, true));
    }
}
// What Space commits after typing word, and the choices offered before it.
std::u16string space(KeyboardSession& session, CandidateAdapter& adapter, const std::u16string& word, int mode,
                     std::vector<std::u16string>* choices = nullptr) {
    type(adapter, word); assert(session.refresh(mode));
    if (choices) *choices = adapter.candidates();
    auto commit = session.commit(true);
    assert(commit.kind == Kind::Commit && adapter.composition().acknowledge(commit.generation, true));
    return commit.text;
}
// The pad's output for source.
std::string pad(PadDocumentWorker& worker, uint64_t generation, const std::string& source, int mode, std::optional<bool> saved,
                std::mutex& mutex, std::condition_variable& ready, std::optional<std::pair<uint64_t, std::string>>& reply) {
    { std::lock_guard<std::mutex> lock(mutex); reply.reset(); }
    worker.submit(generation, source, mode, static_cast<int32_t>(source.size()), nullptr, "{}", saved);
    std::unique_lock<std::mutex> lock(mutex);
    assert(ready.wait_for(lock, std::chrono::seconds(60), [&] { return reply && reply->first == generation; }));
    return reply->second;
}
}
int main(int argc, char** argv) {
    // Nothing saved: the mode decides. A saved choice counts in both Nepali modes, each with its own.
    assert(!saved_nepali_digits(false, 1));
    assert(saved_nepali_digits(true, 0) == false && saved_nepali_digits(true, 1) == true && saved_nepali_digits(true, 7) == true);
    const auto byMode = [](int mode) { return mode == kAllNepali; }; // stands in for the engine here
    assert(nepali_digits_for(kAllNepali, std::nullopt, byMode) && !nepali_digits_for(kNepaliEn, std::nullopt, byMode));
    assert(!nepali_digits_for(kAllNepali, false, byMode) && nepali_digits_for(kNepaliEn, true, byMode));
    assert(nepali_digits_for(kAllNepali, true, [](int) { return false; }));
    assert(!nepali_digits_for(kEnglish, true, byMode) && !nepali_digits_for(kEnglish, std::nullopt, [](int) { return true; }));
    assert(!nepali_digits_for(kAllNepali, std::nullopt, [](int) -> bool { throw 1; })); // no answer: 0-9
    assert(std::wstring(nepali_digits_value(kAllNepali)) == L"NepaliDigits"); // what earlier versions saved
    assert(std::wstring(nepali_digits_value(kNepaliEn)) == L"NepaliDigitsMixed");
    assert(std::wstring(kNepaliDigitsLabel) == L"Nepali digits (१२३)");
    assert(std::wstring(kPurnabiramSpaceLabel) == L"Space before ।");
    if (argc > 2) {
        // The keyboard asks for the digits first, which settles the words for the engine after it.
        NepaliDigitsDefaults defaults(argv[1], argv[2]);
        assert(defaults(kAllNepali));
        Engine engine(argv[1], "", argv[2]);
        std::cout << engine.words_revision() << " " << engine.candidates("qwxqz", kNepaliEn).at(0) << "\n";
        return 0;
    }
    if (argc > 1) {
        NepaliDigitsDefaults defaults(argv[1]);
        assert(defaults(kAllNepali) && !defaults(kNepaliEn) && !defaults(kEnglish) && !defaults(7));
        const auto engineDefault = [&](int mode) { return defaults(mode); };
        assert(nepali_digits_for(kAllNepali, std::nullopt, engineDefault) && !nepali_digits_for(kNepaliEn, std::nullopt, engineDefault));

        Engine engine(argv[1], "");
        // A number starting at the caret: ०-९ in both Nepali modes, not after letters or inside `code`.
        assert(engine.nepali_digits_at("", kAllNepali) && engine.nepali_digits_at("aaja ", kAllNepali));
        assert(!engine.nepali_digits_at("covid", kAllNepali) && !engine.nepali_digits_at("", kEnglish));
        assert(engine.nepali_digits_at("office ", kNepaliEn) && !engine.nepali_digits_at("covid", kNepaliEn));
        assert(!engine.nepali_digits_at("`a ", kAllNepali) && engine.nepali_digits_at("`a` ", kAllNepali));
        // The whole line is read, so a code span that opened more than 64 characters back still counts.
        const std::string long_code = "`" + std::string(80, 'a') + " ";
        assert(!engine.nepali_digits_at(long_code, kAllNepali) && engine.nepali_digits_at(long_code + "` ", kAllNepali));
        assert(!engine.nepali_digits_at("x `a\tb ", kAllNepali) && engine.nepali_digits_at("say \"hi\" \\ \n", kAllNepali));
        CandidateAdapter adapter(3);
        KeyboardSession session(adapter, [&](const std::u16string& word, int mode) { return keyboard_candidates(engine, word, mode); });
        for (int mode : {kNepaliEn, kAllNepali}) {
            engine.set_nepali_digits(true);
            std::vector<std::u16string> choices;
            assert(space(session, adapter, u"3", mode, &choices) == u"३ ");
            assert(choices.size() >= 2 && choices[0] == u"3" && choices[session.selected()] == u"३"); // the typed 3 stays a choice
            assert(space(session, adapter, u"10:30", mode) == u"१०:३० ");
            assert(space(session, adapter, u"3.5", mode) == u"३.५ ");
            for (const auto& word : {u"5kg", u"4G", u"2nd", u"covid19", u"10:30pm", u"ram123@gmail.com", u"https://neptype.com/2083"})
                assert(space(session, adapter, word, mode) == std::u16string(word) + u" ");
            // Esc keeps what was typed.
            type(adapter, u"3"); assert(session.refresh(mode));
            auto literal = session.commit(false, false, true);
            assert(literal.text == u"3" && adapter.composition().acknowledge(literal.generation, true));
            engine.set_nepali_digits(false);
            assert(space(session, adapter, u"3", mode, &choices) == u"3 ");
            assert(space(session, adapter, u"10:30", mode) == u"10:30 ");
        }

        std::mutex mutex; std::condition_variable ready;
        std::optional<std::pair<uint64_t, std::string>> reply;
        PadDocumentWorker worker(argv[1], "", [&](uint64_t generation, Document document, bool success) {
            assert(success);
            { std::lock_guard<std::mutex> lock(mutex); reply = {generation, document.output}; }
            ready.notify_all();
        });
        uint64_t generation = 0;
        assert(pad(worker, ++generation, "3 baje", kAllNepali, std::nullopt, mutex, ready, reply) == "३ बजे");
        assert(worker.digits_default(kAllNepali) == true && worker.digits_default(kNepaliEn) == false && !worker.digits_default(5));
        assert(pad(worker, ++generation, "3 baje", kNepaliEn, std::nullopt, mutex, ready, reply).rfind("3 ", 0) == 0);
        assert(pad(worker, ++generation, "3 baje", kNepaliEn, true, mutex, ready, reply) == "३ बजे");
        assert(pad(worker, ++generation, "3 baje", kAllNepali, false, mutex, ready, reply) == "3 बजे");
        assert(pad(worker, ++generation, "5kg 2083/08/29", kAllNepali, std::nullopt, mutex, ready, reply) == "5kg २०८३/०८/२९");
        // "Space before ।" follows each request, and only the purnabiram changes.
        const auto spaced = [&](bool on) {
            { std::lock_guard<std::mutex> lock(mutex); reply.reset(); }
            worker.submit(++generation, "ma ghar janchu.", kNepaliEn, 15, nullptr, "{}", std::nullopt, on);
            std::unique_lock<std::mutex> lock(mutex);
            assert(ready.wait_for(lock, std::chrono::seconds(60), [&] { return reply && reply->first == generation; }));
            return reply->second;
        };
        assert(spaced(false) == "म घर जान्छु।" && spaced(true) == "म घर जान्छु\u00a0।" && spaced(false) == "म घर जान्छु।");
        std::cout << "Real shared engine: Nepali digits defaults, Space after numbers and the pad\n";
    }
    std::cout << "PASS: Nepali digits setting\n";
}
