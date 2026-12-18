#pragma once
#include "keyboard_session.h"
#include <condition_variable>
#include <cstdint>
#include <functional>
#include <mutex>
#include <optional>
#include <thread>
#include <utility>

namespace neptype {
// Works out a word's suggestions on its own thread, so a typed letter never waits for the engine.
// One lookup runs at a time. A newer one takes the place of one that has not started, so typing
// faster than the engine answers skips the steps between. `ready` is called on the worker thread
// after each answer: it must only tell the owning thread to call `take`.
class CandidateLookups {
public:
    using Ranked = KeyboardSession::Ranked;
    using Work = std::function<Ranked()>;
    explicit CandidateLookups(std::function<void()> ready) : ready_(std::move(ready)) {}
    ~CandidateLookups() {
        { std::lock_guard<std::mutex> lock(mutex_); stopping_ = true; waiting_.reset(); }
        wake_.notify_all();
        if (thread_.joinable()) thread_.join();
    }
    CandidateLookups(const CandidateLookups&) = delete;
    CandidateLookups& operator=(const CandidateLookups&) = delete;
    // The ticket to ask for the answer with. Throws when no thread can be started.
    std::uint64_t submit(Work work) {
        std::uint64_t ticket = 0;
        {
            std::lock_guard<std::mutex> lock(mutex_);
            if (!thread_.joinable()) thread_ = std::thread([this] { run(); });
            ticket = ++last_;
            waiting_ = std::make_pair(ticket, std::move(work));
        }
        wake_.notify_all();
        return ticket;
    }
    // The answer for `ticket`, waiting while it is being worked out. Nothing when it had not
    // started (it is then taken off the list, for the caller to work out), was replaced or dropped.
    std::optional<Ranked> finish(std::uint64_t ticket) {
        std::unique_lock<std::mutex> lock(mutex_);
        if (waiting_ && waiting_->first == ticket) { waiting_.reset(); return std::nullopt; }
        done_.wait(lock, [&] { return running_ != ticket; });
        if (!answer_ || answer_->first != ticket) return std::nullopt;
        auto ranked = std::move(answer_->second);
        answer_.reset();
        return ranked;
    }
    // The newest answer nobody has taken yet, with its ticket.
    std::optional<std::pair<std::uint64_t, Ranked>> take() {
        std::lock_guard<std::mutex> lock(mutex_);
        auto answer = std::move(answer_);
        answer_.reset();
        return answer;
    }
    // Forgets every lookup. One that is running ends on its own and its answer is not kept.
    void drop() {
        std::lock_guard<std::mutex> lock(mutex_);
        waiting_.reset(); answer_.reset(); dropped_ = last_;
    }
private:
    void run() {
        for (;;) {
            std::pair<std::uint64_t, Work> job;
            {
                std::unique_lock<std::mutex> lock(mutex_);
                wake_.wait(lock, [this] { return stopping_ || waiting_.has_value(); });
                if (stopping_) return;
                job = std::move(*waiting_);
                waiting_.reset();
                running_ = job.first;
            }
            Ranked ranked;
            try { ranked = job.second(); } catch (...) { ranked = Ranked{}; ranked.failed = true; }
            job.second = {};
            bool kept = false;
            {
                std::lock_guard<std::mutex> lock(mutex_);
                kept = job.first > dropped_;
                if (kept) answer_ = std::make_pair(job.first, std::move(ranked));
                running_ = 0;
            }
            done_.notify_all();
            if (kept && ready_) { try { ready_(); } catch (...) {} }
        }
    }
    std::function<void()> ready_;
    std::mutex mutex_;
    std::condition_variable wake_, done_;
    std::optional<std::pair<std::uint64_t, Work>> waiting_;
    std::optional<std::pair<std::uint64_t, Ranked>> answer_;
    std::uint64_t last_ = 0, running_ = 0, dropped_ = 0;
    bool stopping_ = false;
    std::thread thread_;
};
}
