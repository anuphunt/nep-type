#pragma once
#include <string>

namespace neptype {
// Typing modes of the Windows keyboard, as the engine numbers them.
// Ctrl+Shift+Space steps Nepali + EN -> All Nepali -> English -> Nepali + EN.
// Nepali + EN or All Nepali is saved for the person (HKCU) and used when the
// keyboard starts; English is never saved, so a restart always types Nepali.
constexpr int kNepaliEn = 0;
constexpr int kEnglish = 1;
constexpr int kAllNepali = 2;

inline int next_mode(int mode) { return mode == kNepaliEn ? kAllNepali : mode == kAllNepali ? kEnglish : kNepaliEn; }

// The mode to start in from the saved value; anything unknown is Nepali + EN.
inline int saved_mode(unsigned long stored) { return stored == kAllNepali ? kAllNepali : kNepaliEn; }

// Whether switching to `mode` changes what is saved.
inline bool saves_mode(int mode) { return mode == kNepaliEn || mode == kAllNepali; }

inline std::wstring mode_name(int mode) {
    return mode == kAllNepali ? L"All Nepali" : mode == kEnglish ? L"English" : L"Nepali + EN";
}

// Header line of the suggestion window.
inline std::wstring mode_line(int mode) { return mode_name(mode) + L"  ·  Ctrl+Shift+Space: change mode"; }

// Shown by the caret for a moment after a switch.
inline std::wstring mode_notice(int mode) { return mode_name(mode) + L"  ·  Ctrl+Shift+Space: next mode"; }
}
