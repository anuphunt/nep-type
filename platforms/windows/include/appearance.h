#pragma once
// Shared app appearance tokens, preference store and palette resolution for the Windows app
// surfaces (typing pad, voice practice and microphone screens). The TSF keyboard/candidate
// window keep their own colours. Portable helpers let tests/run.sh check the same logic.
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <filesystem>
#include <fstream>
#include <optional>
#include <string>
#include <utility>
#include <vector>
#include <cstdlib>
#ifdef _WIN32
#include <windows.h>
#endif

namespace neptype::appearance {

// COLORREF layout (0x00BBGGRR) on Windows; the high byte carries alpha for tokens such as hairline.
using Colour = std::uint32_t;
constexpr Colour color(unsigned r, unsigned g, unsigned b, unsigned alpha = 0) {
    return static_cast<Colour>(r & 0xFFu) | (static_cast<Colour>(g & 0xFFu) << 8) |
           (static_cast<Colour>(b & 0xFFu) << 16) | (static_cast<Colour>(alpha & 0xFFu) << 24);
}
constexpr unsigned red(Colour c) { return c & 0xFFu; }
constexpr unsigned green(Colour c) { return (c >> 8) & 0xFFu; }
constexpr unsigned blue(Colour c) { return (c >> 16) & 0xFFu; }
constexpr unsigned alpha(Colour c) { return (c >> 24) & 0xFFu; }
inline constexpr Colour opaque(Colour c) { return c & 0x00FFFFFFu; }

enum class Preference { system, light, dark };

inline const char* to_string(Preference preference) {
    switch (preference) {
    case Preference::light: return "light";
    case Preference::dark: return "dark";
    default: return "system";
    }
}
inline std::optional<Preference> parse(std::string value) {
    while (!value.empty() && (value.back() == '\r' || value.back() == '\n' || value.back() == ' ' || value.back() == '\t')) value.pop_back();
    std::size_t at = 0;
    while (at < value.size() && (value[at] == ' ' || value[at] == '\t')) ++at;
    value.erase(0, at);
    if (value == "system") return Preference::system;
    if (value == "light") return Preference::light;
    if (value == "dark") return Preference::dark;
    return std::nullopt;
}
inline bool resolved_dark(Preference preference, bool system_dark) {
    switch (preference) {
    case Preference::light: return false;
    case Preference::dark: return true;
    default: return system_dark;
    }
}
inline const wchar_t* label(Preference preference) {
    switch (preference) {
    case Preference::light: return L"Light";
    case Preference::dark: return L"Dark";
    default: return L"System";
    }
}
inline std::pair<std::wstring, std::wstring> state_text(Preference preference, bool dark) {
    switch (preference) {
    case Preference::light: return {L"Light", L"Always light on this device"};
    case Preference::dark: return {L"Dark", L"Always dark on this device"};
    default: return {L"System", std::wstring(L"Following this device (") + (dark ? L"dark" : L"light") + L" now)"};
    }
}

struct Palette {
    bool is_dark = false;
    bool high_contrast = false;
    Colour background, surface, surface2, surface3;
    Colour ink, muted, faint, line, line_strength;
    Colour accent, on_accent, accent_soft, link, brand_blue, ring;
    Colour tint, tint_strength, success, warning;
    Colour chip_background, segmented_track, segmented_active;
    Colour crimson, flag_blue, emblem, hairline;
    Colour prompt_background, prompt_border, press_highlight, text_highlight;
    bool operator==(const Palette& other) const {
        return is_dark == other.is_dark && high_contrast == other.high_contrast &&
               background == other.background && surface == other.surface && surface2 == other.surface2 && surface3 == other.surface3 &&
               ink == other.ink && muted == other.muted && faint == other.faint && line == other.line && line_strength == other.line_strength &&
               accent == other.accent && on_accent == other.on_accent && accent_soft == other.accent_soft &&
               link == other.link && brand_blue == other.brand_blue && ring == other.ring &&
               tint == other.tint && tint_strength == other.tint_strength && success == other.success && warning == other.warning &&
               chip_background == other.chip_background && segmented_track == other.segmented_track && segmented_active == other.segmented_active &&
               crimson == other.crimson && flag_blue == other.flag_blue && emblem == other.emblem && hairline == other.hairline &&
               prompt_background == other.prompt_background && prompt_border == other.prompt_border &&
               press_highlight == other.press_highlight && text_highlight == other.text_highlight;
    }
    bool operator!=(const Palette& other) const { return !(*this == other); }
};

inline Palette light_palette() {
    Palette p{};
    p.background = color(0xF4, 0xF4, 0xF2); p.surface = color(0xFF, 0xFF, 0xFF);
    p.surface2 = color(0xF8, 0xF8, 0xF6); p.surface3 = color(0xEC, 0xEC, 0xE9);
    p.ink = color(0x1D, 0x1D, 0x1C); p.muted = color(0x5F, 0x5F, 0x5B); p.faint = color(0x6F, 0x6F, 0x69);
    p.line = color(0xD9, 0xD9, 0xD4); p.line_strength = color(0xC6, 0xC6, 0xC0);
    p.accent = color(0x24, 0x24, 0x23); p.on_accent = color(0xFB, 0xFB, 0xF9); p.accent_soft = color(0xEC, 0xEC, 0xE8);
    p.link = color(0x0A, 0x5B, 0xD7); p.brand_blue = color(0x0A, 0x63, 0xFF); p.ring = color(0x0A, 0x63, 0xFF);
    p.tint = color(0xEA, 0xF2, 0xFF); p.tint_strength = color(0xCF, 0xE0, 0xFF);
    p.success = color(0x1E, 0x7A, 0x3B); p.warning = color(0x9A, 0x5B, 0x00);
    p.chip_background = color(0xFF, 0xFF, 0xFF); p.segmented_track = color(0xED, 0xED, 0xEA); p.segmented_active = color(0xFF, 0xFF, 0xFF);
    p.crimson = color(0xDC, 0x14, 0x3C); p.flag_blue = color(0x00, 0x38, 0x93); p.emblem = color(0xFF, 0xFF, 0xFF);
    p.hairline = color(24, 24, 22, 18);
    p.prompt_background = color(0xF8, 0xF8, 0xF6); p.prompt_border = color(0xC6, 0xC6, 0xC0);
    p.press_highlight = color(0x1D, 0x1D, 0x1C, 28); p.text_highlight = color(0x0A, 0x63, 0xFF, 64);
    return p;
}
inline Palette dark_palette() {
    Palette p{};
    p.is_dark = true;
    p.background = color(0x1E, 0x1E, 0x1E); p.surface = color(0x27, 0x27, 0x27);
    p.surface2 = color(0x2E, 0x2E, 0x2E); p.surface3 = color(0x38, 0x38, 0x38);
    p.ink = color(0xE8, 0xE8, 0xE8); p.muted = color(0xAA, 0xAA, 0xAA); p.faint = color(0x9A, 0x9A, 0x9A);
    p.line = color(0x3D, 0x3D, 0x3D); p.line_strength = color(0x55, 0x55, 0x55);
    p.accent = color(0xD7, 0xD7, 0xD7); p.on_accent = color(0x22, 0x22, 0x22); p.accent_soft = color(0x35, 0x35, 0x35);
    p.link = color(0x8A, 0xB4, 0xFF); p.brand_blue = color(0x6B, 0xA3, 0xFF); p.ring = color(0x8A, 0xB4, 0xFF);
    p.tint = color(0x1D, 0x31, 0x57); p.tint_strength = color(0x29, 0x45, 0x79);
    p.success = color(0x7A, 0xD4, 0x8B); p.warning = color(0xF0, 0xB4, 0x5B);
    p.chip_background = color(0x2B, 0x2B, 0x2B); p.segmented_track = color(0x2F, 0x2F, 0x2F); p.segmented_active = color(0x3E, 0x3E, 0x3E);
    p.crimson = color(0x7A, 0x11, 0x29); p.flag_blue = color(0x00, 0x38, 0x93); p.emblem = color(0xF3, 0xE4, 0xE7);
    p.hairline = color(255, 255, 255, 18);
    p.prompt_background = color(0x2E, 0x2E, 0x2E); p.prompt_border = color(0x55, 0x55, 0x55);
    p.press_highlight = color(255, 255, 255, 60); p.text_highlight = color(0xD7, 0xD7, 0xD7, 90);
    return p;
}
// Windows high contrast: all app surfaces use the system's colours while the preference stays saved.
inline Palette contrast_palette(Colour window, Colour window_text, Colour highlight, Colour highlight_text) {
    Palette p{};
    p.high_contrast = true;
    p.background = p.surface = p.surface2 = p.surface3 = window;
    p.chip_background = p.segmented_track = p.segmented_active = window;
    p.prompt_background = window; p.prompt_border = window_text;
    p.ink = p.muted = p.faint = window_text;
    p.line = p.line_strength = window_text;
    p.accent = highlight; p.on_accent = highlight_text;
    p.accent_soft = window;
    p.link = p.brand_blue = highlight;
    p.ring = window_text; // the ring sits against highlight-coloured fills such as the selected pill
    p.tint = p.tint_strength = window;
    p.success = p.warning = window_text;
    p.crimson = highlight; p.flag_blue = highlight; p.emblem = highlight_text;
    p.hairline = window_text; p.press_highlight = highlight_text; p.text_highlight = highlight;
    return p;
}

struct State {
    Preference preference = Preference::system;
    bool system_dark = false;
    bool high_contrast = false;
    bool dark = false;
    Palette palette{};
};

inline State resolve(Preference preference, bool system_dark, bool high_contrast,
                     Colour window = color(255, 255, 255), Colour window_text = color(0, 0, 0),
                     Colour highlight = color(0, 120, 215), Colour highlight_text = color(255, 255, 255)) {
    State s{};
    s.preference = preference;
    s.system_dark = system_dark;
    s.high_contrast = high_contrast;
    s.dark = resolved_dark(preference, system_dark);
    s.palette = high_contrast ? contrast_palette(window, window_text, highlight, highlight_text)
                              : (s.dark ? dark_palette() : light_palette());
    return s;
}

// WCAG relative contrast of two opaque sRGB colours.
inline double contrast_ratio(Colour first, Colour second) {
    const auto luminance = [](Colour c) {
        const auto channel = [](unsigned value) {
            const double v = static_cast<double>(value) / 255.0;
            return v <= 0.04045 ? v / 12.92 : std::pow((v + 0.055) / 1.055, 2.4);
        };
        return 0.2126 * channel(red(c)) + 0.7152 * channel(green(c)) + 0.0722 * channel(blue(c));
    };
    const double a = luminance(first), b = luminance(second);
    return (std::max(a, b) + 0.05) / (std::min(a, b) + 0.05);
}
inline bool required_contrast(const Palette& p) {
    const auto text = [&](Colour fg, Colour bg) { return contrast_ratio(fg, bg) >= 4.5; };
    const auto non_text = [&](Colour fg, Colour bg) { return contrast_ratio(fg, bg) >= 3.0; };
    return text(p.ink, p.background) && text(p.ink, p.surface)
        && text(p.muted, p.background) && text(p.muted, p.surface)
        && text(p.faint, p.background) && text(p.faint, p.surface)
        && text(p.link, p.background) && text(p.link, p.surface)
        && text(p.on_accent, p.accent)
        && text(p.success, p.background) && text(p.success, p.surface)
        && text(p.warning, p.background) && text(p.warning, p.surface)
        && non_text(p.emblem, p.crimson)
        && non_text(p.ring, p.background) && non_text(p.ring, p.surface)
        && non_text(p.brand_blue, p.background) && non_text(p.brand_blue, p.surface)
        && non_text(p.accent, p.surface);
}

// Existing installs keep Dark once. Detection happens before the appearance file is written.
inline bool existing_install(const std::filesystem::path& root) {
    if (root.empty()) return false;
    std::error_code error;
    for (const auto* name : {L"draft.txt", L"mode", L"guide", L"learned.json", L"spellings.tsv"}) {
        if (std::filesystem::is_regular_file(root / name, error) && !error) return true;
        error.clear();
    }
    return false;
}
inline std::optional<Preference> read_stored(const std::filesystem::path& root) {
    if (root.empty()) return std::nullopt;
    std::ifstream file(root / L"appearance", std::ios::binary);
    if (!file) return std::nullopt;
    std::string value;
    std::getline(file, value);
    if (value.size() > 32) return std::nullopt;
    return parse(value);
}
inline bool write_preference(const std::filesystem::path& root, Preference preference) {
    if (root.empty()) return false;
    std::error_code error;
    std::filesystem::create_directories(root, error);
    if (error) return false;
    const auto path = root / L"appearance";
    auto temporary = path;
    temporary += L".tmp";
    {
        std::ofstream file(temporary, std::ios::binary | std::ios::trunc);
        if (!file) return false;
        file << to_string(preference) << "\n";
        if (!file) return false;
    }
#ifdef _WIN32
    return MoveFileExW(temporary.c_str(), path.c_str(), MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH) != FALSE;
#else
    std::filesystem::rename(temporary, path, error);
    return !error;
#endif
}
inline Preference read_preference(const std::filesystem::path& root) {
    if (const auto saved = read_stored(root)) return *saved;
    const auto fallback = existing_install(root) ? Preference::dark : Preference::system;
    write_preference(root, fallback);
    return fallback;
}

inline bool system_dark_from_setting(bool present, unsigned long apps_use_light_theme) {
    return present && apps_use_light_theme == 0;
}

#ifdef _WIN32
inline std::filesystem::path state_folder() {
    wchar_t app_data[32768]{};
    const DWORD length = GetEnvironmentVariableW(L"LOCALAPPDATA", app_data, 32768);
    return length > 0 && length < 32768 ? std::filesystem::path(app_data) / L"NepType" : std::filesystem::path{};
}
inline std::filesystem::path default_state_folder() { return state_folder(); }
inline bool system_dark() {
    DWORD light = 1, size = sizeof(light);
    const bool present = RegGetValueW(HKEY_CURRENT_USER, L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize",
                                       L"AppsUseLightTheme", RRF_RT_REG_DWORD, nullptr, &light, &size) == ERROR_SUCCESS;
    return system_dark_from_setting(present, light);
}
inline bool high_contrast_enabled() {
    HIGHCONTRASTW state{}; state.cbSize = sizeof(state);
    return SystemParametersInfoW(SPI_GETHIGHCONTRAST, sizeof(state), &state, 0) && (state.dwFlags & HCF_HIGHCONTRASTON);
}
inline bool animations_enabled() {
    BOOL enabled = TRUE;
    SystemParametersInfoW(SPI_GETCLIENTAREAANIMATION, 0, &enabled, 0);
    return enabled != FALSE;
}
inline State load_state(const std::filesystem::path& root) {
    const auto preference = read_preference(root);
    const bool high = high_contrast_enabled();
    return resolve(preference, system_dark(), high, GetSysColor(COLOR_WINDOW), GetSysColor(COLOR_WINDOWTEXT),
                   GetSysColor(COLOR_HIGHLIGHT), GetSysColor(COLOR_HIGHLIGHTTEXT));
}

#endif

} // namespace neptype::appearance
