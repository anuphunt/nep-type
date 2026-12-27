// The helper's own loader with the real voice library, speech runtime and model:
//   <folder> <clip.wav> <words.txt>     the clip gives its words, twice, and a cancel ends finish
//   <folder> refused                    the runtime is missing or another file: -8, no second try
#include "../voice/voice_library.h"
#include <psapi.h>
#include <algorithm>
#include <chrono>
#include <cstring>
#include <fstream>
#include <iostream>
#include <iterator>
#include <sstream>
#include <thread>
#include <vector>

using namespace neptype::voice;
namespace {
void require(bool value, const std::string& what) { if (!value) throw std::runtime_error(what); }
using Clock = std::chrono::steady_clock;
long since(Clock::time_point start) { return static_cast<long>(std::chrono::duration_cast<std::chrono::milliseconds>(Clock::now() - start).count()); }
std::string file(const wchar_t* path) {
    std::ifstream in(std::filesystem::path(path), std::ios::binary);
    require(in.good(), "A test file is missing");
    return {std::istreambuf_iterator<char>(in), {}};
}
// The samples of a 16 kHz mono file, 16-bit or floating point.
std::vector<int16_t> samples(const std::string& wav) {
    require(wav.size() > 44 && wav.compare(0, 4, "RIFF") == 0, "Not a WAV file");
    uint16_t format = 0, bits = 0;
    for (std::size_t at = 12; at + 8 <= wav.size();) {
        uint32_t size = 0; std::memcpy(&size, wav.data() + at + 4, 4);
        const auto body = at + 8;
        if (wav.compare(at, 4, "fmt ") == 0) {
            uint16_t channels = 0; uint32_t rate = 0;
            std::memcpy(&format, wav.data() + body, 2); std::memcpy(&channels, wav.data() + body + 2, 2);
            std::memcpy(&rate, wav.data() + body + 4, 4); std::memcpy(&bits, wav.data() + body + 14, 2);
            require(channels == 1 && rate == 16000, "The clip is not 16 kHz mono");
        } else if (wav.compare(at, 4, "data") == 0) {
            const auto count = std::min<std::size_t>(size, wav.size() - body) / (bits / 8);
            std::vector<int16_t> out(count);
            if (bits == 16) std::memcpy(out.data(), wav.data() + body, count * 2);
            else { require(bits == 32 && format != 1, "Unknown sample format"); for (std::size_t i = 0; i < count; ++i) { float v = 0; std::memcpy(&v, wav.data() + body + i * 4, 4); out[i] = static_cast<int16_t>(std::clamp(v, -1.0f, 1.0f) * 32767); } }
            return out;
        }
        at = body + size + (size & 1);
    }
    throw std::runtime_error("The clip has no audio");
}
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
    if (argc == 3) {
        const auto ready = voice.ready(), code = voice.load();
        std::cout << "ready " << ready << ", load " << code << "\n";
        require(code == NEPTYPE_VOICE_RUNTIME_LIBRARY, "Expected -8");
        require(!GetModuleHandleW(kVoiceRuntime), "A runtime was loaded");
        const auto again = Clock::now();
        require(voice.load() == code && since(again) < 50, "A failed load was tried again");
        std::cout << "PASS: refused, and the process goes on\n";
        return 0;
    }
    const auto audio = samples(file(argv[2])); const auto reference = file(argv[3]);
    require(voice.ready() == 0, "Not ready: " + std::to_string(voice.ready()));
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
