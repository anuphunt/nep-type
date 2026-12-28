// Prints the shared texts this platform shows, for shared/voice/check.py, and checks the rest here.
#include "voice_cpu.h"
#include "voice_flags.h"
#include "voice_indicator.h"
#include "voice_paths.h"
#include "voice_strings.h"
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <string>
using namespace neptype::voice;
#define CHECK(x) do { if (!(x)) { std::fprintf(stderr, "%s:%d: %s\n", __FILE__, __LINE__, #x); std::exit(1); } } while (0)

static std::string escaped(const std::wstring& text) {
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

    CHECK(voice_flags(true, true, false) == 3 && voice_flags(true, true, true) == 7 && voice_flags(false, false, true) == 4 && voice_flags(false, true, false) == 2 && voice_flags(true, true, false, true) == 11);
    // A processor that lacks one of what the speech engine uses, or a Windows that does not save its registers.
    constexpr unsigned all = 1u << 12 | 1u << 29 | 1u << 27 | 1u << 28, avx2 = 1u << 5;
    CHECK(enough_processor(7, all, avx2, 7) && !enough_processor(6, all, avx2, 7) && !enough_processor(7, all, 0, 7) && !enough_processor(7, all, avx2, 2));
    for (const unsigned one : {12u, 29u, 27u, 28u}) CHECK(!enough_processor(7, all & ~(1u << one), avx2, 7));
    // Wherever voice typing is introduced or switched on, the label is there.
    for (const std::wstring shown : {text::menu_switch, text::ask_title, text::english_mode}) CHECK(shown.find(text::beta) != std::wstring::npos);
    // While it listens it says how to finish and how to cancel, also to a screen reader.
    View view; view.face = View::Face::listening;
    const auto words = indicator_words(view, L"model");
    for (const auto* part : {L"Type", L"Ctrl+Shift+Alt+M", L"finish"}) CHECK(words.hint.find(part) != std::wstring::npos && words.spoken.find(part) != std::wstring::npos);
    CHECK(words.cancel && std::wstring(text::cancel).find(L"Esc") != std::wstring::npos && words.spoken.find(L"Escape") != std::wstring::npos);
    // "Not available" always names the model and stays until it can be read.
    view.face = View::Face::notice; view.reason = Reason::load_failed;
    auto failed = indicator_words(view, L"model"); CHECK(failed.title == text::not_available && failed.footnote == L"model" && failed.close);
    view.code = -8; failed = indicator_words(view, L"model"); CHECK(failed.footnote == L"Error -8 · model" && failed.close);
    CHECK(std::wstring(text::settings_text).find(L"Ctrl+Shift+Alt+M") != std::wstring::npos);
}
int main(int argc, char** argv) {
    rules();
    std::string out = "{\"values\": {\"device\": \"PC\", \"press\": \"Click\", \"settings\": \"Windows Settings\", \"trigger\": \"Press Ctrl+Shift+Alt+M while the NepType keyboard is selected.\"}, \"unused\": ["
        "\"mic_off_text\", \"secure_title\", \"secure_tip\", \"keyboard_title\", \"keyboard_tip\"], \"texts\": {";
    const char* comma = "";
#define NEPTYPE_VOICE_PRINT(key, value) out += comma; out += "\"" #key "\": " + escaped(value); comma = ", ";
    NEPTYPE_VOICE_TEXTS(NEPTYPE_VOICE_PRINT)
    out += "}}";
    if (argc > 1) std::ofstream(argv[1], std::ios::binary) << out; else std::puts(out.c_str());
}
