#pragma once
#include "windows_support.h"

namespace neptype::tsf {
// NepTypeTsf.dll carries icon resource 101 (the full NT app icon, index 0) and,
// from this version on, 102 (the compact ने input-indicator glyph, index 1).
inline constexpr WORD language_profile_icon_resource = 102;
inline constexpr ULONG language_profile_icon_index = 1;

// 1 when icon_file contains the ने glyph, 0 for a DLL from before it was added,
// so pointing the profile back at an older DLL (an upgrade rollback) keeps an icon.
ULONG language_profile_icon_index_for(const std::wstring& icon_file);

// Points the existing CTF language profile at icon_file in HKLM. Fails without
// creating anything when the profile key is missing.
HRESULT update_language_profile_icon(const std::wstring& icon_file);
}
