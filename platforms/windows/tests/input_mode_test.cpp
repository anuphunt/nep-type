#include "input_mode.h"
#include <cstdio>
#include <cstdlib>

using namespace neptype;

static int failures = 0;
static void check(bool ok, const char* name) {
    if (!ok) { std::printf("FAIL %s\n", name); ++failures; }
}

int main() {
    // One shortcut visits every mode and comes back.
    check(next_mode(kNepaliEn) == kAllNepali, "nepali_en_to_all_nepali");
    check(next_mode(kAllNepali) == kEnglish, "all_nepali_to_english");
    check(next_mode(kEnglish) == kNepaliEn, "english_to_nepali_en");
    check(next_mode(99) == kNepaliEn, "unknown_to_nepali_en");
    // Saved values: only the two Nepali modes are kept; English and junk start Nepali + EN.
    check(saved_mode(kAllNepali) == kAllNepali, "saved_all_nepali");
    check(saved_mode(kNepaliEn) == kNepaliEn, "saved_nepali_en");
    check(saved_mode(kEnglish) == kNepaliEn, "saved_english_ignored");
    check(saved_mode(0xffffffffUL) == kNepaliEn, "saved_junk_ignored");
    check(saves_mode(kNepaliEn) && saves_mode(kAllNepali) && !saves_mode(kEnglish), "english_not_saved");
    // The same names as iPhone and Mac.
    check(mode_name(kNepaliEn) == L"Nepali + EN", "name_nepali_en");
    check(mode_name(kAllNepali) == L"All Nepali", "name_all_nepali");
    check(mode_name(kEnglish) == L"English", "name_english");
    check(mode_line(kAllNepali).rfind(L"All Nepali  ·  Ctrl+Shift+Space", 0) == 0, "header_names_mode");
    check(mode_notice(kNepaliEn).rfind(L"Nepali + EN", 0) == 0, "notice_names_mode");
    if (failures) return EXIT_FAILURE;
    std::printf("Input mode: 14 checks passed\n");
    return EXIT_SUCCESS;
}
