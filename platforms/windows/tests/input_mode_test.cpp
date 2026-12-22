#include "input_mode.h"
#include <cstdio>
#include <cstdlib>

using namespace neptype;

static int failures = 0, checks = 0;
static void check(bool ok, const char* name) {
    ++checks;
    if (!ok) { std::printf("FAIL %s\n", name); ++failures; }
}

int main() {
    // Ctrl+Shift+Space, like Option-Z on Mac: English on, and back to the saved Nepali mode.
    check(toggle_english(kNepaliEn, kNepaliEn) == kEnglish, "nepali_en_to_english");
    check(toggle_english(kAllNepali, kAllNepali) == kEnglish, "all_nepali_to_english");
    check(toggle_english(kEnglish, kAllNepali) == kAllNepali, "english_back_to_saved_all_nepali");
    check(toggle_english(kEnglish, kNepaliEn) == kNepaliEn, "english_back_to_saved_nepali_en");
    check(toggle_english(kEnglish, 0xffffffffUL) == kNepaliEn, "english_back_with_junk_saved");
    // Ctrl+Shift+Alt+Space, like Option-Shift-Z: the other Nepali mode, also from English.
    check(swap_nepali(kNepaliEn, kNepaliEn) == kAllNepali, "swap_to_all_nepali");
    check(swap_nepali(kAllNepali, kAllNepali) == kNepaliEn, "swap_to_nepali_en");
    check(swap_nepali(kEnglish, kNepaliEn) == kAllNepali, "swap_from_english_uses_saved");
    check(swap_nepali(kEnglish, kAllNepali) == kNepaliEn, "swap_from_english_uses_saved_all_nepali");
    // Saved values: only the two Nepali modes are kept; English and junk start Nepali + EN.
    check(saved_mode(kAllNepali) == kAllNepali, "saved_all_nepali");
    check(saved_mode(kNepaliEn) == kNepaliEn, "saved_nepali_en");
    check(saved_mode(kEnglish) == kNepaliEn, "saved_english_ignored");
    check(saved_mode(0xffffffffUL) == kNepaliEn, "saved_junk_ignored");
    check(saves_mode(kNepaliEn) && saves_mode(kAllNepali) && !saves_mode(kEnglish), "english_not_saved_for_every_app");
    // The same names as iPhone, Android and Mac.
    check(mode_name(kNepaliEn) == L"Nepali + EN", "name_nepali_en");
    check(mode_name(kAllNepali) == L"All Nepali", "name_all_nepali");
    check(mode_name(kEnglish) == L"English", "name_english");
    check(mode_line(kAllNepali) == L"All Nepali" && mode_line(kAllNepali).find(kEnglishShortcut) == std::wstring::npos, "header_names_mode_only");
    check(mode_notice(kNepaliEn) == L"Nepali + EN  ·  Ctrl+Shift+Space: English", "notice_names_mode");
    check(mode_notice(kEnglish) == L"English  ·  Ctrl+Shift+Space: back to Nepali", "notice_says_how_back");
    check(shortcuts_hint() == L"Ctrl+Shift+Space: English on/off  ·  Ctrl+Shift+Alt+Space: Nepali + EN / All Nepali", "menu_hint");
    // Per-app English: app names are folder-free and lowercase, and only a digest is kept.
    check(app_name(L"C:\\Program Files\\Microsoft Office\\WINWORD.EXE") == L"winword.exe", "app_name_from_path");
    check(app_name(L"notepad.exe") == L"notepad.exe", "app_name_bare");
    check(app_digest(L"winword.exe").size() == 16 && app_digest(L"winword.exe") == app_digest(L"winword.exe"), "digest_stable");
    check(app_digest(L"winword.exe") != app_digest(L"notepad.exe"), "digest_differs");
    check(app_digest(L"winword.exe").find(L"word") == std::wstring::npos, "digest_hides_name");
    EnglishApps apps;
    apps.set(app_digest(L"code.exe"), true);
    check(apps.english(app_digest(L"code.exe")) && !apps.english(app_digest(L"winword.exe")), "english_per_app");
    apps.set(app_digest(L"code.exe"), false);
    check(!apps.english(app_digest(L"code.exe")) && apps.size() == 0, "english_off_forgets_app");
    for (int i = 0; i < 70; ++i) apps.set(app_digest(L"app" + std::to_wstring(i) + L".exe"), true);
    check(apps.size() == EnglishApps::kLimit && !apps.english(app_digest(L"app0.exe")) && apps.english(app_digest(L"app69.exe")), "oldest_apps_dropped");
    const auto round = EnglishApps::parse(apps.serialize());
    check(round.serialize() == apps.serialize(), "list_round_trip");
    const auto damaged = EnglishApps::parse(L"zzzz,0123456789abcdef,,0123456789ABCDEF,0123456789abcdef");
    check(damaged.size() == 1 && damaged.english(L"0123456789abcdef"), "damaged_list_keeps_only_valid");
    check(EnglishApps::parse(L"").size() == 0, "empty_list");
    if (failures) return EXIT_FAILURE;
    std::printf("Input mode: %d checks passed\n", checks);
    return EXIT_SUCCESS;
}
