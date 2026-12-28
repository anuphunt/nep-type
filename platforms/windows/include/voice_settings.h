#pragma once
// The voice typing choices, saved per Windows account beside the keyboard's others. Nothing is
// kept between reads, so open apps follow a change at once.
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include "voice_cpu.h"
#include "voice_flags.h"
#include <filesystem>
#include <optional>

namespace neptype::voice {
inline constexpr wchar_t kSettingsKey[] = L"Software\\NepType\\Keyboard";
inline constexpr wchar_t kSwitchValue[] = L"VoiceTyping", kEnglishWordsValue[] = L"VoiceEnglishWords", kDigitsValue[] = L"VoiceDigits";

inline std::optional<bool> read_choice(const wchar_t* name) {
    DWORD value = 0, size = sizeof(value);
    if (RegGetValueW(HKEY_CURRENT_USER, kSettingsKey, name, RRF_RT_REG_DWORD, nullptr, &value, &size) != ERROR_SUCCESS) return std::nullopt;
    return value != 0;
}
inline bool save_choice(const wchar_t* name, bool on) {
    const DWORD value = on;
    return RegSetKeyValueW(HKEY_CURRENT_USER, kSettingsKey, name, REG_DWORD, &value, sizeof(value)) == ERROR_SUCCESS;
}
// Nothing while the question has not been answered.
inline std::optional<bool> voice_switch() { return read_choice(kSwitchValue); }
inline bool switched_off() { return !voice_switch().value_or(true); }
inline bool english_words() { return read_choice(kEnglishWordsValue).value_or(true); }
inline bool digits() { return read_choice(kDigitsValue).value_or(true); }

// The four voice files are beside this keyboard. A build without voice typing has none of them.
inline bool package_has_voice(const std::filesystem::path& folder) {
    for (const auto* name : {L"NepTypeVoice.exe", L"neptype_voice.dll", L"libcactus.dll", L"voice-model.bin"}) {
        const auto found = GetFileAttributesW((folder / name).c_str());
        if (found == INVALID_FILE_ATTRIBUTES || (found & FILE_ATTRIBUTE_DIRECTORY)) return false;
    }
    return true;
}
inline bool voice_possible(const std::filesystem::path& folder) { return processor_supported() && package_has_voice(folder); }
}
