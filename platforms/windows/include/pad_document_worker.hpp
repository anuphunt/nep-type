#pragma once
#include "../../../shared/cpp/engine.hpp"
#include "nepali_digits.h"
#include "learned_store.h"
#include <array>
#include <condition_variable>
#include <cstdint>
#include <functional>
#include <memory>
#include <mutex>
#include <optional>
#include <thread>
#include <vector>

namespace neptype {
/* The pad's serial, coalescing document worker: shared/cpp/pad_worker.hpp plus
   the Nepali digits and "Space before ।" settings. The engine, and its default for each mode, load on
   this thread, never the UI's. Callbacks must dispatch onto the native UI.

   With `learning`, the worker also keeps the pad's learned word choices: the engine owns
   the rule, the callbacks only read and store its table text, and they run on this thread. */
class PadDocumentWorker {
public:
    struct Learning {
        std::function<std::string()> read;                 // the stored table text
        std::function<bool(const std::string&)> write;     // stores it
        std::function<std::string()> earlier;              // spellings an earlier version saved, as JSON; empty if none
        std::function<void()> forget_earlier;              // called once the table holds them
    };
private:
    struct Pick { std::string roman, value; int32_t mode; };
    std::vector<Pick> picks_;
    struct Voice { std::string raw; uint32_t flags; std::function<void(std::string)> done; };
    std::vector<Voice> voice_;
    bool forget_ = false;
    struct Request { uint64_t generation; std::string source, choice; int32_t mode, caret; bool selecting; std::string preferences; std::optional<bool> savedDigits; bool purnabiramSpace; };
    std::mutex mutex_;
    std::condition_variable ready_;
    std::optional<Request> pending_;
    bool stopping_ = false;
    std::array<std::optional<bool>, 3> defaults_{};
    std::optional<int64_t> words_;
    std::thread thread_;
public:
    using Deliver = std::function<void(uint64_t, Document, bool)>;
    PadDocumentWorker(std::string library, std::string dictionaries, Deliver deliver, Learning learning = {}, std::string words = "") {
        thread_ = std::thread([this, library=std::move(library), dictionaries=std::move(dictionaries), deliver=std::move(deliver),
                               learning=std::move(learning), words=std::move(words)] {
            std::unique_ptr<Engine> engine;
            std::unique_ptr<LearnedStore<Engine>> learned;
            std::string previousPreferences;
            std::optional<bool> previousDigits;
            bool previousSpace = false;
            std::unique_ptr<NepaliDigitsDefaults> defaults;
            try {
                engine = std::make_unique<Engine>(library, dictionaries, words);
                const auto revision = engine->words_revision();
                std::lock_guard<std::mutex> lock(mutex_);
                words_ = revision;
            } catch (...) {}
            if (engine && learning.read && learning.write) {
                try {
                    learned = std::make_unique<LearnedStore<Engine>>(*engine, learning.read, learning.write);
                    const auto saved = learning.earlier ? learning.earlier() : std::string();
                    if (!saved.empty() && learned->import(saved) && learning.forget_earlier) learning.forget_earlier();
                    learned->reload();
                } catch (...) { learned.reset(); }
            }
            try {
                defaults = std::make_unique<NepaliDigitsDefaults>(library, words);
                for (int mode = 0; mode < 3; ++mode) {
                    const bool value = (*defaults)(mode);
                    std::lock_guard<std::mutex> lock(mutex_);
                    defaults_[static_cast<std::size_t>(mode)] = value;
                }
            } catch (...) {}
            for (;;) {
                Request request;
                std::vector<Voice> voice;
                bool document = false;
                std::vector<Pick> picks;
                bool forget = false;
                {
                    std::unique_lock<std::mutex> lock(mutex_);
                    ready_.wait(lock, [this] { return stopping_ || pending_.has_value() || !voice_.empty(); });
                    if (stopping_) {
                        // A word chosen just before the pad lets this worker go is still learned.
                        picks.swap(picks_); forget = forget_;
                        lock.unlock();
                        if (learned && forget) learned->reset();
                        if (learned) for (const auto& pick : picks) learned->pick(pick.roman, pick.value, pick.mode);
                        return;
                    }
                    voice.swap(voice_);
                    document = pending_.has_value();
                    if (document) {
                        request = std::move(*pending_);
                        pending_.reset();
                        picks.swap(picks_);
                        forget = forget_; forget_ = false;
                    }
                }
                for (auto& said : voice) {
                    // What was said is never lost: without an engine it stays as it was heard.
                    std::string text = said.raw;
                    try { if (engine) text = engine->voice_text(said.raw, "", "", 0, said.flags).output; } catch (...) {}
                    said.done(std::move(text));
                }
                if (!document) continue;
                Document result; bool success = false;
                try {
                    if (engine) {
                        if (learned) {
                            // Picks are kept apart from the document asked for, so one is never
                            // lost when a newer request replaces an older one.
                            if (forget) learned->reset();
                            for (const auto& pick : picks) learned->pick(pick.roman, pick.value, pick.mode);
                            request.preferences = learned->preferences();
                        }
                        if (request.preferences != previousPreferences) {
                            engine->set_preferences(request.preferences);
                            previousPreferences = request.preferences;
                        }
                        const bool digits = nepali_digits_for(request.mode, request.savedDigits, [&](int mode) {
                            if (!defaults) throw std::runtime_error("Nepali digits default unavailable");
                            return (*defaults)(mode);
                        });
                        if (previousDigits != digits) {
                            engine->set_nepali_digits(digits);
                            previousDigits = digits;
                        }
                        if (previousSpace != request.purnabiramSpace) {
                            engine->set_purnabiram_space(request.purnabiramSpace);
                            previousSpace = request.purnabiramSpace;
                        }
                        result = engine->document(request.source, request.mode, request.caret,
                                                  request.selecting ? request.choice.c_str() : nullptr);
                        success = true;
                    }
                } catch (...) {}
                deliver(request.generation, std::move(result), success);
            }
        });
    }
    ~PadDocumentWorker() {
        { std::lock_guard<std::mutex> lock(mutex_); stopping_ = true; pending_.reset(); }
        ready_.notify_one();
        if (thread_.joinable()) thread_.join();
    }
    PadDocumentWorker(const PadDocumentWorker&) = delete;
    PadDocumentWorker& operator=(const PadDocumentWorker&) = delete;
    void submit(uint64_t generation, std::string source, int32_t mode, int32_t caret, const char* choice=nullptr,
                std::string preferences="{}", std::optional<bool> savedDigits=std::nullopt, bool purnabiramSpace=false) {
        {
            std::lock_guard<std::mutex> lock(mutex_);
            if (stopping_) return;
            pending_ = Request{generation, std::move(source), choice ? choice : "", mode, caret, choice != nullptr,
                               std::move(preferences), savedDigits, purnabiramSpace};
        }
        ready_.notify_one();
    }
    /* The person chose `value` from the suggestions for `roman`. Counted before the next
       document, which this does not ask for: call submit after it. English never learns. */
    void picked(std::string roman, std::string value, int32_t mode) {
        if (mode == kEnglish) return;
        std::lock_guard<std::mutex> lock(mutex_);
        if (!stopping_ && picks_.size() < 64) picks_.push_back({std::move(roman), std::move(value), mode});
    }
    /* Forgets every learned word before the next document. */
    void forget_learned() {
        std::lock_guard<std::mutex> lock(mutex_);
        picks_.clear(); forget_ = true;
    }
    /* What a practice transcript is written as, in Nepali + EN. It learns nothing and leaves the
       document alone. `done` is called on this worker's thread. */
    void voice(std::string raw, uint32_t flags, std::function<void(std::string)> done) {
        {
            std::lock_guard<std::mutex> lock(mutex_);
            if (stopping_) return;
            voice_.push_back({std::move(raw), flags, std::move(done)});
        }
        ready_.notify_one();
    }
    // The engine's Nepali digits default for mode; nothing until it has loaded.
    std::optional<bool> digits_default(int mode) {
        if (mode < 0 || mode > 2) return std::nullopt;
        std::lock_guard<std::mutex> lock(mutex_);
        return defaults_[static_cast<std::size_t>(mode)];
    }
    // The revision of the words this worker's engine uses; nothing until it has loaded.
    std::optional<int64_t> words_revision() {
        std::lock_guard<std::mutex> lock(mutex_);
        return words_;
    }
};
}
