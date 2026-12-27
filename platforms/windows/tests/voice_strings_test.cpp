// Prints the shared texts this platform shows, for shared/voice/check.py, and checks the rest here.
#include "voice_flags.h"
#include "voice_paths.h"
#include "voice_strings.h"
#include <cstdio>
#include <cstdlib>
#include <string>
using namespace neptype::voice;
#define CHECK(x) do { if (!(x)) { std::fprintf(stderr, "%s:%d: %s\n", __FILE__, __LINE__, #x); std::exit(1); } } while (0)

static std::string json(const std::wstring& text) {
    std::string out = "\"";
    for (const auto ch : text) { char hex[8]; std::snprintf(hex, sizeof hex, "\\u%04x", static_cast<unsigned>(ch) & 0xffff); out += hex; }
    return out + "\"";
}
static void rules() {
    const std::wstring folder = L"C:\\Program Files (x86)\\NepType Keyboard\\versions\\1.2-ab";
    CHECK(helper_allowed(folder, L"\\\\?\\C:\\PROGRAM FILES (X86)\\NepType Keyboard\\versions\\1.2-ab\\neptypevoice.exe"));
    CHECK(helper_allowed(folder + L"\\", L"C:\\Program Files (x86)\\NepType Keyboard\\versions\\1.3-cd\\NepTypeVoice.exe"));
    for (const wchar_t* bad : {L"", L"NepTypeVoice.exe", L"C:\\Program Files (x86)\\NepType Keyboard\\NepTypeVoice.exe",
            L"C:\\Program Files (x86)\\NepType Keyboard\\versions\\NepTypeVoice.exe",
            L"C:\\Program Files (x86)\\NepType Keyboard\\versions\\1.3-cd\\sub\\NepTypeVoice.exe",
            L"C:\\Program Files (x86)\\NepType Keyboard\\versions\\1.3-cd\\Other.exe",
            L"C:\\Program Files (x86)\\NepType Keyboard\\versions\\..\\NepTypeVoice.exe",
            L"C:\\Users\\someone\\versions\\1.2-ab\\NepTypeVoice.exe"}) CHECK(!helper_allowed(folder, bad));
    // Outside an installation only the helper beside the DLL counts.
    CHECK(helper_allowed(L"D:\\build\\Release", L"D:\\build\\Release\\NepTypeVoice.exe") && !helper_allowed(L"D:\\build\\Release", L"D:\\build\\Debug\\NepTypeVoice.exe"));
    CHECK(!helper_allowed(L"", L"\\NepTypeVoice.exe"));

    CHECK(voice_flags(true, true, false) == 3 && voice_flags(true, true, true) == 7 && voice_flags(false, false, true) == 4 && voice_flags(false, true, false) == 2);
    // Wherever voice typing is introduced or switched on, the label is there.
    for (const std::wstring shown : {text::menu_switch, text::ask_title, text::english_mode}) CHECK(shown.find(text::beta) != std::wstring::npos);
    CHECK(std::wstring(text::settings_text).find(L"Ctrl+Shift+Alt+M") != std::wstring::npos);
}
int main() {
    rules();
    std::string out = "{\"values\": {\"device\": \"PC\", \"press\": \"Click\", \"settings\": \"Windows Settings\", \"trigger\": \"Press Ctrl+Shift+Alt+M while the NepType keyboard is selected.\"}, \"unused\": ["
        "\"mic_off_text\", \"secure_title\", \"secure_tip\", \"keyboard_title\", \"keyboard_tip\"], \"texts\": {";
    const char* comma = "";
#define NEPTYPE_VOICE_PRINT(key, value) out += comma; out += "\"" #key "\": " + json(value); comma = ", ";
    NEPTYPE_VOICE_TEXTS(NEPTYPE_VOICE_PRINT)
    std::puts((out + "}}").c_str());
}
