#pragma once
#include "windows_support.h"

namespace neptype::tsf {
// The TSF language profile uses the second icon resource in NepTypeTsf.dll:
// 0 is the full NT app icon, 1 is the compact ने input-indicator glyph.
inline constexpr ULONG language_profile_icon_index = 1;

// Updates the CTF language-profile icon metadata in HKLM after an upgrade.
HRESULT update_language_profile_icon(const std::wstring& icon_file,
                                     ULONG icon_index = language_profile_icon_index);
}
