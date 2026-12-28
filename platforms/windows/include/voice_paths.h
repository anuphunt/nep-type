#pragma once
// Which program a text service or the pad accepts as the voice helper. Worked out from the folder
// of its own keyboard DLL, never from a well-known folder: that differs inside a 32-bit program.
#include <cwctype>
#include <string>

namespace neptype::voice {
inline constexpr wchar_t kHelperProgram[] = L"NepTypeVoice.exe";
namespace paths {
inline std::wstring plain(std::wstring path) { // full paths as Windows gives them
    if (path.rfind(L"\\\\?\\UNC\\", 0) == 0) path = L"\\\\" + path.substr(8);
    else if (path.rfind(L"\\\\?\\", 0) == 0) path = path.substr(4);
    for (auto& ch : path) ch = ch == L'/' ? L'\\' : static_cast<wchar_t>(std::towlower(static_cast<std::wint_t>(ch)));
    while (path.size() > 3 && path.back() == L'\\') path.pop_back();
    return path;
}
inline std::wstring parent(const std::wstring& path) { const auto at = path.rfind(L'\\'); return at == std::wstring::npos ? std::wstring() : path.substr(0, at); }
inline std::wstring name(const std::wstring& path) { const auto at = path.rfind(L'\\'); return at == std::wstring::npos ? path : path.substr(at + 1); }
}
// The helper beside the DLL, or in another version's folder of the same installation, so apps that
// still hold an older keyboard can use the helper a newer one started, and the reverse.
inline bool helper_allowed(const std::wstring& dll_folder, const std::wstring& program) {
    using namespace paths;
    const auto own = plain(dll_folder), other = plain(program);
    if (own.empty() || other.find(L"\\..\\") != std::wstring::npos || name(other) != plain(kHelperProgram)) return false;
    const auto folder = parent(other);
    if (folder == own) return true;
    return name(parent(own)) == L"versions" && parent(folder) == parent(own);
}
}
