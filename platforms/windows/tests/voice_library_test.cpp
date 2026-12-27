// The helper's own loader with the real voice library, speech runtime and model:
//   <folder> <clip.wav> <words.txt>     the clip gives its words, twice, and a cancel ends finish
//   <folder> refused                    the runtime is missing or another file: -8, no second try
//   <folder> other-version              its voice library has another interface: nothing else is called
// Copies of either library in the current folder or on PATH are never used.
#include "../voice/voice_library.h"
#include "voice_wav.h"
#include <psapi.h>
#include <algorithm>
#include <chrono>
#include <iostream>
#include <sstream>
#include <thread>
#include <vector>

using namespace neptype::voice;
namespace {
void require(bool value, const std::string& what) { if (!value) throw std::runtime_error(what); }
using Clock = std::chrono::steady_clock;
long since(Clock::time_point start) { return static_cast<long>(std::chrono::duration_cast<std::chrono::milliseconds>(Clock::now() - start).count()); }
void* begin(VoiceEngine& voice, const std::vector<int16_t>& audio) {
    void* session = voice.start(16000);
    require(session != nullptr, "No session: " + std::to_string(voice.last_error()));
    for (std::size_t at = 0; at < audio.size(); at += 1600)
        require(voice.feed(session, audio.data() + at, static_cast<int32_t>(std::min<std::size_t>(1600, audio.size() - at))) >= 0, "Audio was refused");
    return session;
}
void words_of(const std::string& text, const std::string& reference) {
    std::istringstream wanted(reference); std::string word; int total = 0, found = 0;
    while (wanted >> word) { ++total; std::istringstream heard(text); for (std::string other; heard >> other;) if (other == word) { ++found; break; } }
    std::cout << found << " of " << total << " words\n";
    require(total && found * 5 >= total * 3, "Too few of the clip's words were recognised");
}
int run(int argc, wchar_t** argv) {
    require(argc == 3 || argc == 4, "Wrong arguments");
    require(restrict_dll_search(), "The DLL search could not be restricted");
    VoiceLibrary voice(argv[1]);
    const auto own = [&] {
        wchar_t loaded[32768]{}; const auto library = GetModuleHandleW(kVoiceLibrary);
        require(library && GetModuleFileNameW(library, loaded, 32768), "No voice library was loaded");
        require(std::filesystem::equivalent(loaded, std::filesystem::path(argv[1]) / kVoiceLibrary), "A voice library from another folder was loaded");
    };
    if (argc == 3 && std::wstring(argv[2]) == L"other-version") {
        require(voice.ready() == kWrongLibrary && voice.load() == kWrongLibrary, "Another interface was accepted"); own();
        const auto called = reinterpret_cast<int (*)()>(GetProcAddress(GetModuleHandleW(kVoiceLibrary), "calls"));
        require(called && called() == 0 && voice.model().empty(), "Something else of it was called");
        std::cout << "PASS: another interface version is refused\n";
        return 0;
    }
    if (argc == 3) {
        const auto ready = voice.ready(), code = voice.load();
        std::cout << "ready " << ready << ", load " << code << "\n";
        require(code == NEPTYPE_VOICE_RUNTIME_LIBRARY, "Expected -8"); own();
        require(!GetModuleHandleW(kVoiceRuntime), "A runtime was loaded");
        const auto again = Clock::now();
        require(voice.load() == code && since(again) < 50, "A failed load was tried again");
        std::cout << "PASS: refused, and the process goes on\n";
        return 0;
    }
    const auto audio = neptype::test::read_wav(argv[2]); const auto reference = neptype::test::read_file(argv[3]);
    require(voice.ready() == 0, "Not ready: " + std::to_string(voice.ready()));
    own();
    std::cout << "model " << voice.model() << "\n";
    auto start = Clock::now();
    const auto code = voice.load();
    std::cout << "load " << code << " in " << since(start) << " ms\n";
    require(code == 0, "The model did not load");
    std::string first;
    for (int turn = 0; turn < 2; ++turn) {
        auto* session = begin(voice, audio);
        start = Clock::now();
        const auto result = voice.finish(session);
        std::cout << "finish " << since(start) << " ms for " << audio.size() / 16 << " ms of audio\n";
        voice.destroy(session);
        require(result.status == Finished::Status::ok, "No text");
        words_of(result.text, reference);
        if (turn) require(result.text == first, "The second session gave another text"); else first = result.text;
    }
    auto* session = begin(voice, audio);
    long cancelled = 0;
    std::thread other([&] { std::this_thread::sleep_for(std::chrono::milliseconds(20)); const auto at = Clock::now(); voice.cancel(session); cancelled = since(at); });
    start = Clock::now();
    const auto result = voice.finish(session);
    std::cout << "finish ended " << since(start) << " ms after a cancel from another thread\n";
    other.join(); voice.destroy(session);
    require(result.status == Finished::Status::cancelled && cancelled < 100, "The cancel did not take effect");
    PROCESS_MEMORY_COUNTERS memory{}; memory.cb = sizeof(memory);
    K32GetProcessMemoryInfo(GetCurrentProcess(), &memory, sizeof(memory));
    std::cout << "peak memory " << memory.PeakWorkingSetSize / 1048576 << " MB\nPASS: the real voice library through the helper's loader\n";
    return 0;
}
}
int wmain(int argc, wchar_t** argv) {
    try { return run(argc, argv); }
    catch (const std::exception& error) { std::cerr << "FAILED: " << error.what() << "\n"; return 1; }
}
