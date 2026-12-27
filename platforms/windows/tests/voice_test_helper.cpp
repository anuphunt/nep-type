// The helper with a microphone and, unless a folder is given, a speech library of the tests' own.
// It is built as NepTypeVoice.exe in a folder of its own and is never packaged.
//   --phrases <file>     UTF-8, one phrase a line; each is "heard" after a third of a second
//   --library <folder> --clip <wav>   the real library, with the clip as the microphone
//   --crash <marker> [--fast]   ends as a crash with the marker in its memory
//   --pipe <name>  --idle <ms>  --pad <program>  --hang (finish never returns)  --slow-load <ms>  --slow-finish <ms>
#include "../voice/voice_app.h"
#include "../voice/voice_library.h"
#include "voice_wav.h"
#include <atomic>
#include <map>
#include <sstream>

using namespace neptype::voice;
namespace {
class Script final : public VoiceEngine {
    std::vector<std::string> phrases_; std::size_t next_ = 0; int fed_ = 0; bool loaded_ = false;
    std::atomic<bool> cancelled_{false};
public:
    int slow = 0, slow_finish = 0; bool hang = false;
    explicit Script(const std::string& text) { std::istringstream in(text); for (std::string line; std::getline(in, line);) { if (!line.empty() && line.back() == '\r') line.pop_back(); if (!line.empty()) phrases_.push_back(line); } }
    int32_t ready() override { return 0; }
    int32_t load() override { if (!loaded_) Sleep(static_cast<DWORD>(slow)); loaded_ = true; return 0; }
    std::string model() override { return "test-model"; }
    void* start(uint32_t) override { fed_ = 0; cancelled_ = false; return this; }
    int32_t feed(void*, const int16_t*, int32_t) override {
        if (next_ == phrases_.size()) return NEPTYPE_VOICE_WAITING;
        return ++fed_ < 4 ? NEPTYPE_VOICE_SPEECH : NEPTYPE_VOICE_END_OF_SPEECH;
    }
    std::string partial(void*) override { return next_ < phrases_.size() ? phrases_[next_] : ""; }
    Finished finish(void*) override {
        while (hang) Sleep(100);
        Sleep(static_cast<DWORD>(slow_finish));
        if (cancelled_) return {Finished::Status::cancelled, 0, ""};
        if (next_ == phrases_.size() || !fed_) return {Finished::Status::no_speech, 0, ""};
        return {Finished::Status::ok, 0, phrases_[next_++]};
    }
    void cancel(void*) override { cancelled_ = true; }
    void destroy(void*) override {}
    int32_t last_error() override { return 0; }
};
// The clip once, then silence, at the speed of a microphone.
class Tape final : public Capture {
    std::vector<int16_t> clip_; std::thread thread_; Owned quit_ = make_event();
public:
    explicit Tape(std::vector<int16_t> clip) : clip_(std::move(clip)) {}
    ~Tape() override { stop(); }
    Reason start(Audio audio, std::function<void()>, std::int32_t&) override {
        ResetEvent(quit_.get());
        thread_ = std::thread([this, audio] {
            for (std::size_t at = 0;; at += 1600) {
                std::vector<int16_t> chunk(1600);
                if (at < clip_.size()) std::copy_n(clip_.begin() + static_cast<std::ptrdiff_t>(at), std::min<std::size_t>(1600, clip_.size() - at), chunk.begin());
                if (WaitForSingleObject(quit_.get(), 100) == WAIT_OBJECT_0) return;
                audio(chunk.data(), chunk.size());
            }
        });
        return Reason::none;
    }
    void stop() override { SetEvent(quit_.get()); if (thread_.joinable()) thread_.join(); }
};
}
int wmain(int argc, wchar_t** argv) try {
    std::map<std::wstring, std::wstring> option;
    for (int i = 1; i < argc; ++i) { const std::wstring name = argv[i]; option[name] = name == L"--hang" || name == L"--fast" || i + 1 == argc ? L"" : argv[++i]; }
    const auto has = [&](const wchar_t* name) { return option.count(name) != 0; };
    if (!restrict_dll_search()) return 1;
    no_crash_reports();
    if (has(L"--crash")) { // with what was said in memory, as text and as sound
        std::string marker; for (const auto ch : option[L"--crash"]) marker.push_back(static_cast<char>(ch));
        std::string text; for (int i = 0; i < 64; ++i) text += marker + "-SPOKEN ";
        std::vector<int16_t> sound(16000, 12345);
        printf("crashing with %zu bytes and %d\n", text.size(), sound[1]); fflush(stdout);
        if (has(L"--fast")) __fastfail(FAST_FAIL_FATAL_APP_EXIT);
        *reinterpret_cast<volatile int*>(static_cast<intptr_t>(sound[0] - 12345)) = static_cast<int>(text.size());
    }
    const auto own = own_identity();
    if (!own) return 1;
    SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    if (FAILED(CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED))) return 1;
    std::unique_ptr<VoiceEngine> engine;
    if (has(L"--library")) engine = std::make_unique<VoiceLibrary>(option[L"--library"]);
    else {
        auto script = std::make_unique<Script>(has(L"--phrases") ? neptype::test::read_file(option[L"--phrases"]) : "");
        script->hang = has(L"--hang"); if (has(L"--slow-load")) script->slow = std::stoi(option[L"--slow-load"]);
        if (has(L"--slow-finish")) script->slow_finish = std::stoi(option[L"--slow-finish"]);
        engine = std::move(script);
    }
    Tape tape(has(L"--clip") ? neptype::test::read_wav(option[L"--clip"]) : std::vector<int16_t>());
    VoiceApp::Parts parts{*engine, tape, has(L"--pipe") ? option[L"--pipe"] : pipe_name(*own), *own,
        [pad = option[L"--pad"]](const Connection& c) { return same_file(c.program(), pad); }};
    if (has(L"--idle")) parts.idle = std::stoi(option[L"--idle"]);
    VoiceApp app(GetModuleHandleW(nullptr), std::move(parts));
    if (!app.open()) return 2;
    return app.run();
} catch (const std::exception& error) { fprintf(stderr, "test helper: %s\n", error.what()); return 3; }
