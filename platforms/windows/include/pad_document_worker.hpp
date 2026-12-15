#pragma once
#include "../../../shared/cpp/engine.hpp"
#include "nepali_digits.h"
#include <array>
#include <condition_variable>
#include <cstdint>
#include <functional>
#include <memory>
#include <mutex>
#include <optional>
#include <thread>

namespace neptype {
/* The pad's serial, coalescing document worker: shared/cpp/pad_worker.hpp plus
   the Nepali digits setting. The engine, and its default for each mode, load on
   this thread, never the UI's. Callbacks must dispatch onto the native UI. */
class PadDocumentWorker {
    struct Request { uint64_t generation; std::string source, choice; int32_t mode, caret; bool selecting; std::string preferences; std::optional<bool> savedDigits; };
    std::mutex mutex_;
    std::condition_variable ready_;
    std::optional<Request> pending_;
    bool stopping_ = false;
    std::array<std::optional<bool>, 3> defaults_{};
    std::thread thread_;
public:
    using Deliver = std::function<void(uint64_t, Document, bool)>;
    PadDocumentWorker(std::string library, std::string dictionaries, Deliver deliver) {
        thread_ = std::thread([this, library=std::move(library), dictionaries=std::move(dictionaries), deliver=std::move(deliver)] {
            std::unique_ptr<Engine> engine;
            std::string previousPreferences;
            std::optional<bool> previousDigits;
            std::unique_ptr<NepaliDigitsDefaults> defaults;
            try { engine = std::make_unique<Engine>(library, dictionaries); } catch (...) {}
            try {
                defaults = std::make_unique<NepaliDigitsDefaults>(library);
                for (int mode = 0; mode < 3; ++mode) {
                    const bool value = (*defaults)(mode);
                    std::lock_guard<std::mutex> lock(mutex_);
                    defaults_[static_cast<std::size_t>(mode)] = value;
                }
            } catch (...) {}
            for (;;) {
                Request request;
                {
                    std::unique_lock<std::mutex> lock(mutex_);
                    ready_.wait(lock, [this] { return stopping_ || pending_.has_value(); });
                    if (stopping_) return;
                    request = std::move(*pending_);
                    pending_.reset();
                }
                Document result; bool success = false;
                try {
                    if (engine) {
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
                std::string preferences="{}", std::optional<bool> savedDigits=std::nullopt) {
        {
            std::lock_guard<std::mutex> lock(mutex_);
            if (stopping_) return;
            pending_ = Request{generation, std::move(source), choice ? choice : "", mode, caret, choice != nullptr,
                               std::move(preferences), savedDigits};
        }
        ready_.notify_one();
    }
    // The engine's Nepali digits default for mode; nothing until it has loaded.
    std::optional<bool> digits_default(int mode) {
        if (mode < 0 || mode > 2) return std::nullopt;
        std::lock_guard<std::mutex> lock(mutex_);
        return defaults_[static_cast<std::size_t>(mode)];
    }
};
}
