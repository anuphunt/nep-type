#pragma once
// The samples of a 16 kHz mono WAV file, 16-bit or floating point.
#include <algorithm>
#include <chrono>
#include <cstdint>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <iterator>
#include <stdexcept>
#include <string>
#include <thread>
#include <vector>

namespace neptype::test {
inline std::string read_file(const std::filesystem::path& path) {
    std::ifstream in(path, std::ios::binary);
    if (!in.good()) throw std::runtime_error("A test file is missing");
    return {std::istreambuf_iterator<char>(in), {}};
}
// All of it or an error: with an older file left in place, a test's helper would hear the older words.
// Another program, such as a virus scanner, may have the file open for a moment.
inline void write_file(const std::filesystem::path& path, const std::string& text) {
    for (int tries = 0; tries < 100; ++tries) {
        std::ofstream out(path, std::ios::binary); out << text; out.close();
        if (out.good()) return;
        std::this_thread::sleep_for(std::chrono::milliseconds(50));
    }
    throw std::runtime_error("A test file could not be written: " + path.filename().string());
}
inline std::vector<int16_t> read_wav(const std::filesystem::path& path) {
    const auto wav = read_file(path);
    const auto need = [](bool ok, const char* what) { if (!ok) throw std::runtime_error(what); };
    need(wav.size() > 44 && wav.compare(0, 4, "RIFF") == 0, "Not a WAV file");
    uint16_t format = 0, bits = 0;
    for (std::size_t at = 12; at + 8 <= wav.size();) {
        uint32_t size = 0; std::memcpy(&size, wav.data() + at + 4, 4);
        const auto body = at + 8;
        if (wav.compare(at, 4, "fmt ") == 0) {
            uint16_t channels = 0; uint32_t rate = 0;
            std::memcpy(&format, wav.data() + body, 2); std::memcpy(&channels, wav.data() + body + 2, 2);
            std::memcpy(&rate, wav.data() + body + 4, 4); std::memcpy(&bits, wav.data() + body + 14, 2);
            need(channels == 1 && rate == 16000, "The clip is not 16 kHz mono");
        } else if (wav.compare(at, 4, "data") == 0) {
            need(bits == 16 || (bits == 32 && format != 1), "Unknown sample format");
            const auto count = std::min<std::size_t>(size, wav.size() - body) / (bits / 8);
            std::vector<int16_t> out(count);
            if (bits == 16) std::memcpy(out.data(), wav.data() + body, count * 2);
            else for (std::size_t i = 0; i < count; ++i) { float v = 0; std::memcpy(&v, wav.data() + body + i * 4, 4); out[i] = static_cast<int16_t>(std::clamp(v, -1.0f, 1.0f) * 32767); }
            return out;
        }
        at = body + size + (size & 1);
    }
    throw std::runtime_error("The clip has no audio");
}
}
