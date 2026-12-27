#include "voice_link.h"

namespace neptype::voice {
namespace {
constexpr DWORD kStartLimit = 5000, kWriteLimit = 300;
}
VoiceLink::VoiceLink(HWND window, UINT ready, std::filesystem::path folder, std::wstring pipe)
    : window_(window), ready_(ready), folder_(std::move(folder)), pipe_(std::move(pipe)) { thread_ = std::thread([this] { run(); }); }
VoiceLink::~VoiceLink() { SetEvent(quit_.get()); thread_.join(); }

void VoiceLink::send(std::vector<Message> messages) {
    if (messages.empty()) return;
    std::lock_guard<std::mutex> lock(gate_);
    for (auto& m : messages) out_.push_back(std::move(m));
    SetEvent(queued_.get());
}
std::vector<VoiceLink::Report> VoiceLink::take() { std::lock_guard<std::mutex> lock(gate_); return std::exchange(reports_, {}); }
void VoiceLink::report(Event event, Message message) {
    { std::lock_guard<std::mutex> lock(gate_); reports_.push_back({event, std::move(message), static_cast<std::int64_t>(GetTickCount64())}); }
    PostMessageW(window_, ready_, 0, 0);
}

bool VoiceLink::start_helper(Owned& process) {
    const auto program = folder_ / kHelperProgram;
    // Not the app's current folder, which the helper would then keep from being removed.
    wchar_t system[MAX_PATH]{};
    if (!GetSystemDirectoryW(system, MAX_PATH)) return false;
    // Out of the app's job where Windows allows it, so that the helper does not end with the app.
    for (const DWORD flags : {static_cast<DWORD>(CREATE_BREAKAWAY_FROM_JOB), 0ul}) {
        STARTUPINFOW startup{}; startup.cb = sizeof(startup); startup.dwFlags = STARTF_FORCEOFFFEEDBACK;
        PROCESS_INFORMATION started{};
        if (CreateProcessW(program.c_str(), nullptr, nullptr, nullptr, FALSE, flags, nullptr, system, &startup, &started)) {
            CloseHandle(started.hThread); process = Owned(started.hProcess); return true;
        }
    }
    return false;
}
Owned VoiceLink::connect(Event& problem) {
    problem = Event::unavailable;
    const auto own = own_identity();
    if (!own || !may_use_voice(*own)) return {};
    const auto name = pipe_.empty() ? pipe_name(*own) : pipe_;
    const auto since = GetTickCount64();
    Owned helper; int starts = 0;
    for (;;) {
        // The helper may read who this is, never act as this person.
        Owned pipe(CreateFileW(name.c_str(), GENERIC_READ | GENERIC_WRITE, 0, nullptr, OPEN_EXISTING, FILE_FLAG_OVERLAPPED | SECURITY_SQOS_PRESENT | SECURITY_IDENTIFICATION, nullptr));
        if (pipe) {
            DWORD mode = PIPE_READMODE_MESSAGE; ULONG process = 0, session = 0;
            if (!SetNamedPipeHandleState(pipe.get(), &mode, nullptr, nullptr) || !GetNamedPipeServerProcessId(pipe.get(), &process) ||
                !GetNamedPipeServerSessionId(pipe.get(), &session) || session != own->session ||
                !helper_allowed(real_path(folder_.wstring()), program_of(static_cast<DWORD>(process)))) return {};
            return pipe;
        }
        const auto error = GetLastError();
        if (error != ERROR_FILE_NOT_FOUND && error != ERROR_PIPE_BUSY) return {};
        // A helper that was just ending can stand in the way of the one started here: once more then.
        if (error == ERROR_FILE_NOT_FOUND && (!starts || (starts < 3 && WaitForSingleObject(helper.get(), 0) == WAIT_OBJECT_0))) {
            if (!pipe_.empty() || !start_helper(helper)) return {};
            ++starts;
        }
        if (GetTickCount64() - since >= kStartLimit || WaitForSingleObject(quit_.get(), 30) == WAIT_OBJECT_0) return {};
    }
}

void VoiceLink::run() {
    Event problem = Event::unavailable;
    PipeEnd pipe(connect(problem));
    if (!pipe.handle()) { report(problem); return; }
    Message hello; hello.type = Type::hello;
    bool open = pipe.write(encode(hello), kWriteLimit) && pipe.ask();
    const HANDLE waits[] = {quit_.get(), pipe.arrived(), queued_.get()};
    // The first answer says whether both speak the same version; nothing is sent before it.
    bool answered = false;
    while (open) {
        const auto wait = WaitForMultipleObjects(answered ? 3 : 2, waits, FALSE, INFINITE);
        const bool quit = wait == WAIT_OBJECT_0;
        if (wait == WAIT_OBJECT_0 + 1) {
            const auto bytes = pipe.take();
            if (!bytes) break;
            const auto message = decode(*bytes);
            if (!message) { problem = version_of(*bytes) != kProtocol ? Event::restart : Event::closed; report(problem); return; }
            if (!answered && message->type != Type::ready) break;
            answered = true;
            report(Event::message, *message);
            open = pipe.ask();
        }
        if ((quit && answered) || wait == WAIT_OBJECT_0 + 2) {
            std::vector<Message> out;
            { std::lock_guard<std::mutex> lock(gate_); out.swap(out_); ResetEvent(queued_.get()); }
            for (const auto& m : out) if (!(open = open && pipe.write(encode(m), kWriteLimit))) break;
        }
        if (quit) return;
    }
    report(answered ? Event::closed : Event::unavailable);
}
}
