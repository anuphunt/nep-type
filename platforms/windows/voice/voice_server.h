#pragma once
// The helper's side of the pipe: only programs of the same person and session, at the ordinary
// integrity level, get past `hello`.
#include "../include/voice_desk.h"
#include "voice_windows.h"
#include <atomic>
#include <functional>
#include <memory>
#include <mutex>
#include <thread>

namespace neptype::voice {
class Connection final : public Client {
public:
    explicit Connection(Owned pipe) : pipe_(std::move(pipe)) {}
    // From any thread; never waits. An app that reads too slowly loses its connection.
    void send(const Message& message) override;
    void close() { SetEvent(quit_.get()); }
    DWORD process() const { return process_; }
    const std::wstring& program() const { return program_; }
private:
    friend class PipeServer;
    void run(class PipeServer& server, const std::shared_ptr<Connection>& self);
    bool admitted(const Identity& own);
    PipeEnd pipe_;
    Owned quit_ = make_event(), queued_ = make_event();
    // Kept open, so that the number cannot come to mean another program.
    Owned client_; DWORD process_ = 0; std::wstring program_;
    std::mutex gate_; std::vector<Message> out_;
};

class PipeServer {
public:
    using Post = std::function<void(std::function<void()>)>;
    // Both are called through `post`, in order. `code`: what `ready` says to a new app.
    struct Handler {
        std::function<void(const std::shared_ptr<Connection>&, const Message&)> message;
        std::function<void(const std::shared_ptr<Connection>&)> gone;
        std::function<std::int32_t()> code;
    };
    PipeServer(std::wstring name, Identity own, Post post, Handler handler) : name_(std::move(name)), own_(std::move(own)), post_(std::move(post)), handler_(std::move(handler)) {}
    ~PipeServer();
    // False when the name is taken: this program must not serve then.
    bool open();
private:
    friend class Connection;
    Owned instance(bool first);
    void accept();
    struct Served { std::shared_ptr<Connection> connection; std::thread thread; std::shared_ptr<std::atomic<bool>> over; };
    const std::wstring name_; const Identity own_; const Post post_; const Handler handler_;
    Owned quit_ = make_event(), first_;
    std::vector<Served> served_; // the accepting thread's, and the destructor's after it
    std::thread thread_;
};
}
