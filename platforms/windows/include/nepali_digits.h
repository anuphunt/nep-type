#pragma once
#include "../../../shared/include/neptype_engine.h"
#include "../../../shared/cpp/engine_pack.hpp"
#include "input_mode.h"
#include <array>
#include <filesystem>
#include <functional>
#include <optional>
#include <stdexcept>
#include <string>
#ifdef _WIN32
#include <windows.h>
#else
#include <dlfcn.h>
#endif

namespace neptype {
// "Nepali digits (१२३)": whether numbers are written ०-९. Nepali + EN and All Nepali each
// have a choice of their own, shared by the keyboard and the typing pad and kept per Windows
// user as a DWORD in HKCU\Software\NepType\Keyboard. Without one the engine's default for the
// mode holds. English always types 0-9.
constexpr const wchar_t* kNepaliDigitsLabel = L"Nepali digits (१२३)";
constexpr const wchar_t* kKeyboardSettingsKey = L"Software\\NepType\\Keyboard";
// All Nepali keeps the name from when it was the only mode with the choice.
inline const wchar_t* nepali_digits_value(int mode) { return mode == kAllNepali ? L"NepaliDigits" : L"NepaliDigitsMixed"; }
// "Space before ।": whether each purnabiram NepType writes has a space before it. Kept in
// the same place for the keyboard and the pad, and off until the person turns it on.
constexpr const wchar_t* kPurnabiramSpaceLabel = L"Space before ।";
constexpr const wchar_t* kPurnabiramSpaceValue = L"PurnabiramSpace";

// The saved choice from a stored DWORD; nothing when no value is stored.
inline std::optional<bool> saved_nepali_digits(bool stored, unsigned long value) {
    if (!stored) return std::nullopt;
    return value != 0;
}

// What to type in `mode`: the choice saved for it, else its default. English: 0-9.
inline bool nepali_digits_for(int mode, std::optional<bool> saved, const std::function<bool(int)>& mode_default) {
    if (mode == kEnglish) return false;
    if (saved) return *saved;
    try { return mode_default(mode); } catch (...) { return false; }
}

// Asks the shared engine library for the default of each mode, once.
class NepaliDigitsDefaults {
#ifdef _WIN32
    HMODULE library_ = nullptr;
#else
    void* library_ = nullptr;
#endif
    decltype(&neptype_engine_query) query_ = nullptr;
    decltype(&neptype_string_destroy) destroy_ = nullptr;
    std::array<std::optional<bool>, 3> known_{};
    template<class T> T symbol(const char* name) {
#ifdef _WIN32
        return reinterpret_cast<T>(GetProcAddress(library_, name));
#else
        return reinterpret_cast<T>(dlsym(library_, name));
#endif
    }
    void unload() noexcept {
#ifdef _WIN32
        if (library_) FreeLibrary(library_);
#else
        if (library_) dlclose(library_);
#endif
        library_ = nullptr;
    }
public:
    // words: the folder with a saved word update, as for Engine. This can be the first use of the
    // library in the process, which settles the words for every later one.
    explicit NepaliDigitsDefaults(const std::string& library, const std::string& words = "") {
        if (words.find('\0') != std::string::npos) throw std::runtime_error("Invalid words folder");
        if (library.find('\0') != std::string::npos || !std::filesystem::u8path(library).is_absolute())
            throw std::runtime_error("Shared engine path must be absolute");
#ifdef _WIN32
        library_ = LoadLibraryExW(std::filesystem::u8path(library).c_str(), nullptr,
                                  LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR | LOAD_LIBRARY_SEARCH_DEFAULT_DIRS);
#else
        library_ = dlopen(library.c_str(), RTLD_NOW | RTLD_LOCAL);
#endif
        if (!library_) throw std::runtime_error("Shared engine could not be loaded");
        query_ = symbol<decltype(query_)>("neptype_engine_query");
        destroy_ = symbol<decltype(destroy_)>("neptype_string_destroy");
        if (!query_ || !destroy_) { unload(); throw std::runtime_error("Shared engine symbol unavailable"); }
#ifdef _WIN32
        try { load_engine_pack(library_, library); } catch (...) { unload(); throw; }
#endif
        if (!words.empty()) {
            const auto load = symbol<decltype(&neptype_words_load)>("neptype_words_load");
            if (!load) { unload(); throw std::runtime_error("Shared engine symbol unavailable"); }
            load(words.c_str());
        }
    }
    ~NepaliDigitsDefaults() { unload(); }
    NepaliDigitsDefaults(const NepaliDigitsDefaults&) = delete;
    NepaliDigitsDefaults& operator=(const NepaliDigitsDefaults&) = delete;
    // The engine's nepaliDigitsDefault for mode 0, 1 or 2.
    bool operator()(int mode) {
        if (mode < 0 || mode > 2) return false;
        auto& known = known_[static_cast<std::size_t>(mode)];
        if (!known) {
            const auto request = "{\"op\":\"nepaliDigitsDefault\",\"mode\":" + std::to_string(mode) + "}";
            char* reply = query_(request.c_str());
            if (!reply) throw std::runtime_error("Shared engine rejected request");
            const std::string value(reply);
            destroy_(reply);
            if (value != "true" && value != "false") throw std::runtime_error("Unexpected engine reply");
            known = value == "true";
        }
        return *known;
    }
};

#ifdef _WIN32
inline std::optional<bool> load_nepali_digits(int mode) {
    DWORD value = 0, size = sizeof(value);
    const bool stored = RegGetValueW(HKEY_CURRENT_USER, kKeyboardSettingsKey, nepali_digits_value(mode),
                                     RRF_RT_REG_DWORD, nullptr, &value, &size) == ERROR_SUCCESS;
    return saved_nepali_digits(stored, value);
}
inline bool save_nepali_digits(int mode, bool on) {
    const DWORD value = on ? 1 : 0;
    return RegSetKeyValueW(HKEY_CURRENT_USER, kKeyboardSettingsKey, nepali_digits_value(mode), REG_DWORD,
                           &value, sizeof(value)) == ERROR_SUCCESS;
}
inline bool load_purnabiram_space() {
    DWORD value = 0, size = sizeof(value);
    return RegGetValueW(HKEY_CURRENT_USER, kKeyboardSettingsKey, kPurnabiramSpaceValue,
                        RRF_RT_REG_DWORD, nullptr, &value, &size) == ERROR_SUCCESS && value != 0;
}
inline bool save_purnabiram_space(bool on) {
    const DWORD value = on ? 1 : 0;
    return RegSetKeyValueW(HKEY_CURRENT_USER, kKeyboardSettingsKey, kPurnabiramSpaceValue, REG_DWORD,
                           &value, sizeof(value)) == ERROR_SUCCESS;
}
// The keyboard's saved mode (Nepali + EN or All Nepali).
inline int load_keyboard_mode() {
    DWORD value = 0, size = sizeof(value);
    if (RegGetValueW(HKEY_CURRENT_USER, kKeyboardSettingsKey, L"NepaliMode", RRF_RT_REG_DWORD, nullptr, &value, &size) != ERROR_SUCCESS)
        return kNepaliEn;
    return saved_mode(value);
}
#endif
}
