#pragma once
// Loads neptype_voice.dll from one folder. Only NepTypeVoice.exe and its tests do this. The speech
// runtime beside it (libcactus.dll) is opened by the voice library itself, which checks its hash
// first: nothing here loads or links it. The library checks the model file as well.
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include "../include/voice_cpu.h"
#include "../include/voice_engine.h"
#include <atomic>
#include <filesystem>
#include <mutex>
#include <werapi.h>

namespace neptype::voice {
inline constexpr wchar_t kVoiceLibrary[] = L"neptype_voice.dll";
inline constexpr wchar_t kVoiceRuntime[] = L"libcactus.dll";
inline constexpr wchar_t kVoiceModel[] = L"voice-model.bin";

// Before anything else in the process: no DLL is ever found through the current folder or PATH.
inline bool restrict_dll_search() { return SetDefaultDllDirectories(LOAD_LIBRARY_SEARCH_SYSTEM32) != FALSE; }
// What was said is in the helper's memory: no crash report may hold it.
inline void no_crash_reports() {
    SetErrorMode(SEM_FAILCRITICALERRORS | SEM_NOGPFAULTERRORBOX);
    WerSetFlags(WER_FAULT_REPORTING_FLAG_NOHEAP);
}

class VoiceLibrary final : public VoiceEngine {
    const std::filesystem::path folder_;
    HMODULE library_ = nullptr;
    std::mutex opening_, loading_;
    bool opened_ = false, loaded_ = false;
    int32_t problem_ = 0;
    std::atomic<int32_t> failed_{0}; // the load
#define NEPTYPE_VOICE_FUNCTIONS(use) \
    use(abi_version) use(model_id) use(supported) use(set_runtime_library) use(load_path) \
    use(session_start) use(session_feed_i16) use(session_partial) use(session_finish) \
    use(session_cancel) use(session_destroy) use(last_error_code) use(string_destroy)
#define NEPTYPE_VOICE_POINTER(name) decltype(&neptype_voice_##name) name##_ = nullptr;
    NEPTYPE_VOICE_FUNCTIONS(NEPTYPE_VOICE_POINTER)
#undef NEPTYPE_VOICE_POINTER

    std::string taken(char* value) {
        if (!value) return {};
        std::string text(value);
        string_destroy_(value);
        return text;
    }
    int32_t open() {
        if (!processor_supported()) return kNoProcessor;
        library_ = LoadLibraryExW((folder_ / kVoiceLibrary).c_str(), nullptr, LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR | LOAD_LIBRARY_SEARCH_SYSTEM32);
        if (!library_) return kNoLibrary;
        abi_version_ = reinterpret_cast<decltype(abi_version_)>(GetProcAddress(library_, "neptype_voice_abi_version"));
        if (!abi_version_ || abi_version_() != 1) return kWrongLibrary; // and nothing else of it is called
#define NEPTYPE_VOICE_BIND(name) \
        name##_ = reinterpret_cast<decltype(name##_)>(GetProcAddress(library_, "neptype_voice_" #name)); \
        if (!name##_) return kWrongLibrary;
        NEPTYPE_VOICE_FUNCTIONS(NEPTYPE_VOICE_BIND)
#undef NEPTYPE_VOICE_BIND
        if (!supported_()) return NEPTYPE_VOICE_UNSUPPORTED;
        if (const auto code = set_runtime_library_((folder_ / kVoiceRuntime).u8string().c_str())) return code;
        return GetFileAttributesW((folder_ / kVoiceModel).c_str()) == INVALID_FILE_ATTRIBUTES ? kNoModelFile : 0;
    }
public:
    explicit VoiceLibrary(std::filesystem::path folder) : folder_(std::move(folder)) {}
    VoiceLibrary(const VoiceLibrary&) = delete;
    VoiceLibrary& operator=(const VoiceLibrary&) = delete;
    // The library stays in the process: it has no verified way to be unloaded.

    // Never waits for a load that runs on another thread.
    int32_t ready() override {
        if (const auto failed = failed_.load()) return failed;
        std::lock_guard<std::mutex> lock(opening_);
        if (!opened_) { opened_ = true; problem_ = open(); }
        return problem_;
    }
    int32_t load() override {
        if (const auto problem = ready()) return problem;
        std::lock_guard<std::mutex> lock(loading_);
        if (loaded_ || failed_) return failed_;
        failed_ = load_path_((folder_ / kVoiceModel).u8string().c_str());
        loaded_ = failed_ == 0;
        return failed_;
    }
    std::string model() override { return model_id_ ? model_id_() : ""; }
    void* start(uint32_t rate) override { return session_start_(rate); }
    int32_t feed(void* session, const int16_t* samples, int32_t count) override { return session_feed_i16_(session, samples, count); }
    std::string partial(void* session) override {
        const auto json = taken(session_partial_(session));
        return json_string(json, "committed").value_or("") + json_string(json, "pending").value_or("");
    }
    Finished finish(void* session) override { return read_finished(taken(session_finish_(session))); }
    void cancel(void* session) override { session_cancel_(session); }
    void destroy(void* session) override { session_destroy_(session); }
    int32_t last_error() override { return last_error_code_ ? last_error_code_() : NEPTYPE_VOICE_RUNTIME; }
#undef NEPTYPE_VOICE_FUNCTIONS
};
}
