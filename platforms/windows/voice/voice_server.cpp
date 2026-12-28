#include "voice_server.h"
#include <algorithm>

namespace neptype::voice {
namespace {
constexpr DWORD kHelloLimit = 2000, kWriteLimit = 2000;
constexpr std::size_t kQueueLimit = 256, kConnections = 64;
}

void Connection::send(const Message& message) {
    std::lock_guard<std::mutex> lock(gate_);
    if (out_.size() >= kQueueLimit) { SetEvent(quit_.get()); return; }
    out_.push_back(message);
    SetEvent(queued_.get());
}
// Windows lets a server see who its client is only after it has read something from it.
bool Connection::admitted(const Identity& own) {
    ULONG session = 0, process = 0;
    if (!GetNamedPipeClientSessionId(pipe_.handle(), &session) || session != own.session || !GetNamedPipeClientProcessId(pipe_.handle(), &process)) return false;
    client_ = Owned(OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, process));
    process_ = process;
    if (client_) program_ = program_of(client_.get());
    if (!ImpersonateNamedPipeClient(pipe_.handle())) return false;
    HANDLE raw = nullptr;
    const bool opened = OpenThreadToken(GetCurrentThread(), TOKEN_QUERY, TRUE, &raw) != FALSE;
    Owned token(opened ? raw : nullptr);
    if (!RevertToSelf()) TerminateProcess(GetCurrentProcess(), 1); // never go on as somebody else
    const auto client = opened ? read_identity(token.get()) : std::nullopt;
    return client && client->user == own.user && client->session == own.session && may_use_voice(*client);
}
void Connection::run(PipeServer& server, const std::shared_ptr<Connection>& self) {
    if (!pipe_.ask()) return;
    const HANDLE hello[] = {quit_.get(), pipe_.arrived()};
    if (WaitForMultipleObjects(2, hello, FALSE, kHelloLimit) != WAIT_OBJECT_0 + 1) return;
    const auto first = pipe_.take();
    if (!first || !admitted(server.own_)) return;
    const auto greeting = decode(*first);
    Message ready; ready.type = Type::ready;
    if (!greeting) {
        // Another version of NepType: it is told so, and nothing it asks is done.
        if (const auto version = version_of(*first); version && version != kProtocol && pipe_.write(encode(ready), kWriteLimit) && pipe_.ask()) WaitForMultipleObjects(2, hello, FALSE, kHelloLimit);
        return;
    }
    if (greeting->type != Type::hello) return;
    ready.code = server.handler_.code();
    if (!pipe_.write(encode(ready), kWriteLimit)) return;
    // What the app said comes first, also when it has closed its end and nothing can be sent to it.
    const HANDLE waits[] = {quit_.get(), pipe_.arrived(), queued_.get()};
    bool writes = true;
    while (pipe_.ask()) {
        const auto wait = WaitForMultipleObjects(writes ? 3 : 2, waits, FALSE, writes ? INFINITE : kWriteLimit);
        if (wait == WAIT_OBJECT_0 + 2) {
            std::vector<Message> out;
            { std::lock_guard<std::mutex> lock(gate_); out.swap(out_); ResetEvent(queued_.get()); }
            for (const auto& m : out) if (!(writes = pipe_.write(encode(m), kWriteLimit))) break;
        } else if (wait == WAIT_OBJECT_0 + 1) {
            const auto bytes = pipe_.take();
            const auto message = bytes ? decode(*bytes) : std::nullopt;
            // Only what an app may say.
            if (!message || message->type == Type::hello || message->type >= Type::ready) break;
            server.post_([&server, self, m = *message] { server.handler_.message(self, m); });
        } else break;
    }
    server.post_([&server, self] { server.handler_.gone(self); });
}

Owned PipeServer::instance(bool first) {
    // Only this person, and nothing below an ordinary program may read or write it.
    const auto rule = L"D:P(A;;GA;;;" + own_.user + L")S:(ML;;NWNR;;;ME)";
    SECURITY_ATTRIBUTES access{sizeof(access), nullptr, FALSE};
    if (!ConvertStringSecurityDescriptorToSecurityDescriptorW(rule.c_str(), SDDL_REVISION_1, &access.lpSecurityDescriptor, nullptr)) return {};
    Owned pipe(CreateNamedPipeW(name_.c_str(), PIPE_ACCESS_DUPLEX | FILE_FLAG_OVERLAPPED | (first ? FILE_FLAG_FIRST_PIPE_INSTANCE : 0),
        PIPE_TYPE_MESSAGE | PIPE_READMODE_MESSAGE | PIPE_WAIT | PIPE_REJECT_REMOTE_CLIENTS, PIPE_UNLIMITED_INSTANCES,
        static_cast<DWORD>(kMessageLimit), static_cast<DWORD>(kMessageLimit), 0, &access));
    LocalFree(access.lpSecurityDescriptor);
    return pipe;
}
bool PipeServer::open() {
    first_ = instance(true);
    if (!first_) return false;
    thread_ = std::thread([this] { accept(); });
    return true;
}
void PipeServer::accept() {
    const auto connected = make_event();
    Owned pipe = std::move(first_);
    for (;;) {
        if (!pipe) {
            // Out of resources for the moment. The name stays ours as long as an app is connected.
            if (WaitForSingleObject(quit_.get(), 200) == WAIT_OBJECT_0) return;
            pipe = instance(false); continue;
        }
        OVERLAPPED waiting{}; waiting.hEvent = connected.get();
        ResetEvent(connected.get());
        bool there = ConnectNamedPipe(pipe.get(), &waiting) != FALSE;
        if (!there) {
            const auto error = GetLastError();
            if (error == ERROR_PIPE_CONNECTED) there = true;
            else if (error == ERROR_IO_PENDING) {
                const HANDLE waits[] = {quit_.get(), connected.get()};
                DWORD size = 0;
                if (WaitForMultipleObjects(2, waits, FALSE, INFINITE) == WAIT_OBJECT_0) {
                    CancelIoEx(pipe.get(), &waiting); GetOverlappedResult(pipe.get(), &waiting, &size, TRUE); return;
                }
                there = GetOverlappedResult(pipe.get(), &waiting, &size, FALSE) != FALSE;
            }
        }
        served_.erase(std::remove_if(served_.begin(), served_.end(), [](Served& s) { if (!*s.over) return false; s.thread.join(); return true; }), served_.end());
        // The next instance before this one can go away, so that nobody else can take the name.
        Owned next = instance(false);
        if (there && served_.size() < kConnections) {
            auto connection = std::make_shared<Connection>(std::move(pipe));
            auto over = std::make_shared<std::atomic<bool>>(false);
            served_.push_back({connection, std::thread([this, connection, over] { connection->run(*this, connection); connection->pipe_.close(); *over = true; }), over});
        }
        pipe = std::move(next);
    }
}
PipeServer::~PipeServer() {
    SetEvent(quit_.get());
    if (thread_.joinable()) thread_.join();
    for (auto& s : served_) s.connection->close();
    for (auto& s : served_) s.thread.join();
}
}
