#pragma once
#include <algorithm>
#include <cstdint>
#include <cwctype>
#include <string>
#include <vector>
#ifdef _WIN32
#include <windows.h>
#endif

namespace neptype {
// Typing modes of the Windows keyboard, as the engine numbers them. The rules
// are the Mac keyboard's (Option-Z, Option-Shift-Z):
// - Ctrl+Shift+Space turns English on, and back off to the saved Nepali mode.
// - Ctrl+Shift+Alt+Space swaps Nepali + EN and All Nepali. That choice is saved
//   for the person (HKCU) and holds in every app. From English it also leaves English.
// - English belongs to the app it was turned on in. Other apps keep typing Nepali.
//   It is kept while the app runs; with "Remember my language for each app" it is
//   also kept across restarts, as hashed app names only.
constexpr int kNepaliEn = 0;
constexpr int kEnglish = 1;
constexpr int kAllNepali = 2;

// The mode to start in from the saved value; anything unknown is Nepali + EN.
inline int saved_mode(unsigned long stored) { return stored == kAllNepali ? kAllNepali : kNepaliEn; }

// Ctrl+Shift+Space: English on, or back to the saved Nepali mode.
inline int toggle_english(int mode, unsigned long saved) { return mode == kEnglish ? saved_mode(saved) : kEnglish; }

// Ctrl+Shift+Alt+Space: the other Nepali mode. From English, the other one from the saved mode.
inline int swap_nepali(int mode, unsigned long saved) {
    const int from = mode == kEnglish ? saved_mode(saved) : saved_mode(static_cast<unsigned long>(mode));
    return from == kAllNepali ? kNepaliEn : kAllNepali;
}

// Whether switching to `mode` changes what is saved for every app.
inline bool saves_mode(int mode) { return mode == kNepaliEn || mode == kAllNepali; }

inline std::wstring mode_name(int mode) {
    return mode == kAllNepali ? L"All Nepali" : mode == kEnglish ? L"English" : L"Nepali + EN";
}

constexpr const wchar_t* kEnglishShortcut = L"Ctrl+Shift+Space";
constexpr const wchar_t* kNepaliShortcut = L"Ctrl+Shift+Alt+Space";
// The menu line, like the Mac input menu's "Option-Z: English on/off · Option-Shift-Z: ...".
inline std::wstring shortcuts_hint() {
    return std::wstring(kEnglishShortcut) + L": English on/off  ·  " + kNepaliShortcut + L": Nepali + EN / All Nepali";
}

// Header line of the suggestion window.
inline std::wstring mode_line(int mode) { return mode_name(mode) + L"  ·  " + kEnglishShortcut + L": English on/off"; }

// Shown by the caret for a moment after a switch.
inline std::wstring mode_notice(int mode) {
    return mode_name(mode) + L"  ·  " + (mode == kEnglish ? std::wstring(kEnglishShortcut) + L": back to Nepali"
                                                          : std::wstring(kEnglishShortcut) + L": English");
}

// The app's name for the per-app memory: the program file name, lowercased, without folders.
inline std::wstring app_name(const std::wstring& path) {
    const auto slash = path.find_last_of(L"\\/");
    std::wstring name = slash == std::wstring::npos ? path : path.substr(slash + 1);
    for (auto& c : name) c = static_cast<wchar_t>(std::towlower(c));
    return name;
}

// A one-way 64-bit FNV-1a of the app name as 16 hex digits: the only thing saved about an app.
inline std::wstring app_digest(const std::wstring& name) {
    std::uint64_t hash = 0xcbf29ce484222325ULL;
    for (wchar_t c : name) {
        for (int shift = 0; shift < 32; shift += 8) {
            hash ^= static_cast<std::uint64_t>((static_cast<std::uint32_t>(c) >> shift) & 0xff);
            hash *= 0x100000001b3ULL;
        }
    }
    static const wchar_t* digits = L"0123456789abcdef";
    std::wstring out(16, L'0');
    for (int i = 15; i >= 0; --i) { out[static_cast<std::size_t>(i)] = digits[hash & 0xf]; hash >>= 4; }
    return out;
}

// Apps (as digests) where English was left on, most recent last, at most 64.
class EnglishApps {
public:
    static constexpr std::size_t kLimit = 64;
    // Reads the saved list. Anything malformed is dropped, so a damaged value types Nepali.
    static EnglishApps parse(const std::wstring& stored) {
        EnglishApps apps;
        std::size_t start = 0;
        while (start <= stored.size()) {
            const auto end = std::min(stored.find(L',', start), stored.size());
            const auto item = stored.substr(start, end - start);
            const bool valid = item.size() == 16 &&
                std::all_of(item.begin(), item.end(), [](wchar_t c) { return (c >= L'0' && c <= L'9') || (c >= L'a' && c <= L'f'); });
            if (valid) apps.set(item, true);
            start = end + 1;
        }
        return apps;
    }
    std::wstring serialize() const {
        std::wstring out;
        for (const auto& item : order_) { if (!out.empty()) out += L','; out += item; }
        return out;
    }
    bool english(const std::wstring& digest) const { return std::find(order_.begin(), order_.end(), digest) != order_.end(); }
    void set(const std::wstring& digest, bool english) {
        order_.erase(std::remove(order_.begin(), order_.end(), digest), order_.end());
        if (!english) return;
        order_.push_back(digest);
        if (order_.size() > kLimit) order_.erase(order_.begin());
    }
    std::size_t size() const { return order_.size(); }
private:
    std::vector<std::wstring> order_;
};

constexpr const wchar_t* kRememberAppsLabel = L"Remember my language for each app";
constexpr const wchar_t* kRememberAppsNote = L"Saved only on this PC. Turn off to erase.";

#ifdef _WIN32
constexpr const wchar_t* kModeSettingsKey = L"Software\\NepType\\Keyboard";
inline bool remember_apps() {
    DWORD value = 0, size = sizeof(value);
    return RegGetValueW(HKEY_CURRENT_USER, kModeSettingsKey, L"RememberAppLanguage", RRF_RT_REG_DWORD, nullptr, &value, &size) == ERROR_SUCCESS && value != 0;
}
inline EnglishApps load_english_apps() {
    wchar_t buffer[2048]{}; DWORD size = sizeof(buffer);
    if (RegGetValueW(HKEY_CURRENT_USER, kModeSettingsKey, L"EnglishApps", RRF_RT_REG_SZ, nullptr, buffer, &size) != ERROR_SUCCESS) return {};
    return EnglishApps::parse(buffer);
}
inline void save_english_apps(const EnglishApps& apps) {
    const auto text = apps.serialize();
    RegSetKeyValueW(HKEY_CURRENT_USER, kModeSettingsKey, L"EnglishApps", REG_SZ, text.c_str(), static_cast<DWORD>((text.size() + 1) * sizeof(wchar_t)));
}
// Turning it on starts an empty list; turning it off erases the list.
inline void set_remember_apps(bool on) {
    const DWORD value = on ? 1 : 0;
    RegSetKeyValueW(HKEY_CURRENT_USER, kModeSettingsKey, L"RememberAppLanguage", REG_DWORD, &value, sizeof(value));
    HKEY key = nullptr;
    if (RegOpenKeyExW(HKEY_CURRENT_USER, kModeSettingsKey, 0, KEY_SET_VALUE, &key) == ERROR_SUCCESS) {
        RegDeleteValueW(key, L"EnglishApps");
        RegCloseKey(key);
    }
}
#endif
}
