#include "us_keyboard_layout.h"
#include <cstdio>
#include <cstdlib>

using namespace neptype;

static int failures = 0, checks = 0;
static void check(char16_t actual, char16_t expected, const char* name) {
    ++checks;
    if (actual != expected) {
        std::printf("FAIL %s: got U+%04x, expected U+%04x\n", name,
                    static_cast<unsigned>(actual), static_cast<unsigned>(expected));
        ++failures;
    }
}
static void check(bool actual, bool expected, const char* name) {
    ++checks;
    if (actual != expected) {
        std::printf("FAIL %s: got %s, expected %s\n", name, actual ? "true" : "false",
                    expected ? "true" : "false");
        ++failures;
    }
}

int main() {
    // The keys from the reported word (asdfg ;kljh) stay Roman under the
    // built-in Nepali layout, whose virtual keys are the US ones.
    check(us_keyboard_character('A', 0x1e, false, false, false), u'a', "a");
    check(us_keyboard_character('S', 0x1f, false, false, false), u's', "s");
    check(us_keyboard_character('D', 0x20, false, false, false), u'd', "d");
    check(us_keyboard_character('F', 0x21, false, false, false), u'f', "f");
    check(us_keyboard_character('G', 0x22, false, false, false), u'g', "g");
    check(us_keyboard_character(0xba, 0x27, false, false, false), u';', "semicolon");
    check(us_keyboard_character('K', 0x25, false, false, false), u'k', "k");
    check(us_keyboard_character('L', 0x26, false, false, false), u'l', "l");
    check(us_keyboard_character('J', 0x24, false, false, false), u'j', "j");
    check(us_keyboard_character('H', 0x23, false, false, false), u'h', "h");
    check(us_keyboard_character('N', 0x31, false, false, false), u'n', "n");
    check(us_keyboard_character('M', 0x32, false, false, false), u'm', "m");

    // Shift and Caps Lock, including both together.
    check(us_keyboard_character('A', 0x1e, true, false, false), u'A', "shift_a");
    check(us_keyboard_character('A', 0x1e, false, true, false), u'A', "caps_a");
    check(us_keyboard_character('A', 0x1e, true, true, false), u'a', "shift_caps_a");
    check(us_keyboard_character('Z', 0x2c, false, true, false), u'Z', "caps_z");
    check(us_keyboard_character('1', 0x02, false, true, false), u'1', "caps_digit");
    check(us_keyboard_character('1', 0x02, true, false, false), u'!', "shift_1");
    check(us_keyboard_character('2', 0x03, true, false, false), u'@', "shift_2");
    check(us_keyboard_character('3', 0x04, true, false, false), u'#', "shift_3");
    check(us_keyboard_character('4', 0x05, true, false, false), u'$', "shift_4");
    check(us_keyboard_character('5', 0x06, true, false, false), u'%', "shift_5");
    check(us_keyboard_character('6', 0x07, true, false, false), u'^', "shift_6");
    check(us_keyboard_character('7', 0x08, true, false, false), u'&', "shift_7");
    check(us_keyboard_character('8', 0x09, true, false, false), u'*', "shift_8");
    check(us_keyboard_character('9', 0x0a, true, false, false), u'(', "shift_9");
    check(us_keyboard_character('0', 0x0b, true, false, false), u')', "shift_0");

    // US punctuation, not the Nepali layout's parentheses, danda and signs.
    check(us_keyboard_character(0xbd, 0x0c, false, false, false), u'-', "minus");
    check(us_keyboard_character(0xbd, 0x0c, true, false, false), u'_', "underscore");
    check(us_keyboard_character(0xbb, 0x0d, false, false, false), u'=', "equals");
    check(us_keyboard_character(0xbb, 0x0d, true, false, false), u'+', "plus");
    check(us_keyboard_character(0xdb, 0x1a, false, false, false), u'[', "left_bracket");
    check(us_keyboard_character(0xdb, 0x1a, true, false, false), u'{', "left_brace");
    check(us_keyboard_character(0xdd, 0x1b, false, false, false), u']', "right_bracket");
    check(us_keyboard_character(0xdd, 0x1b, true, false, false), u'}', "right_brace");
    check(us_keyboard_character(0xba, 0x27, true, false, false), u':', "colon");
    check(us_keyboard_character(0xde, 0x28, false, false, false), u'\'', "apostrophe");
    check(us_keyboard_character(0xde, 0x28, true, false, false), u'"', "quote");
    check(us_keyboard_character(0xc0, 0x29, false, false, false), u'`', "backtick");
    check(us_keyboard_character(0xc0, 0x29, true, false, false), u'~', "tilde");
    check(us_keyboard_character(0xdc, 0x2b, false, false, false), u'\\', "backslash");
    check(us_keyboard_character(0xdc, 0x2b, true, false, false), u'|', "pipe");
    check(us_keyboard_character(0xbc, 0x33, false, false, false), u',', "comma");
    check(us_keyboard_character(0xbc, 0x33, true, false, false), u'<', "less");
    check(us_keyboard_character(0xbe, 0x34, false, false, false), u'.', "period");
    check(us_keyboard_character(0xbe, 0x34, true, false, false), u'>', "greater");
    check(us_keyboard_character(0xbf, 0x35, false, false, false), u'/', "slash");
    check(us_keyboard_character(0xbf, 0x35, true, false, false), u'?', "question");
    check(us_keyboard_character(0x20, 0x39, false, false, false), u' ', "space");

    // A layout that assigns another virtual key to a physical key still reads
    // the US key at that scan code; a missing scan code uses the virtual key.
    check(us_keyboard_character('F', 0x1e, false, false, false), u'a', "scan_overrides_vk");
    check(us_keyboard_character('A', 0, false, false, false), u'a', "vk_without_scan");
    check(us_keyboard_character(0xbf, 0, true, false, false), u'?', "oem_without_scan");

    // Numpad digits need Num Lock; operators work either way.
    check(us_keyboard_character(0x61, 0x4f, false, false, true), u'1', "numpad1_on");
    check(us_keyboard_character(0x61, 0x4f, false, false, false), 0, "numpad1_off");
    check(us_keyboard_character(0x65, 0x4c, false, false, true), u'5', "numpad5_on");
    check(us_keyboard_character(0x6a, 0x37, false, false, false), u'*', "multiply");
    check(us_keyboard_character(0x6b, 0x4e, false, false, false), u'+', "add");
    check(us_keyboard_character(0x6d, 0x4a, false, false, false), u'-', "subtract");
    check(us_keyboard_character(0x6f, 0x35, false, false, false), u'/', "divide");
    check(us_keyboard_character(0x6e, 0x53, false, false, true), u'.', "decimal_on");
    check(us_keyboard_character(0x6e, 0x53, false, false, false), 0, "decimal_off");

    // Keys that do not type text.
    check(us_keyboard_character(0x0d, 0x1c, false, false, false), 0, "enter");
    check(us_keyboard_character(0x08, 0x0e, false, false, false), 0, "backspace");
    check(us_keyboard_character(0x09, 0x0f, false, false, false), 0, "tab");
    check(us_keyboard_character(0x1b, 0x01, false, false, false), 0, "escape");
    check(us_keyboard_character(0x25, 0, false, false, false), 0, "left");
    check(us_keyboard_character(0xaf, 0x30, false, false, false), 0, "volume_up");
    check(us_keyboard_character(0xad, 0x20, false, false, false), 0, "mute");
    check(us_keyboard_character(0xe7, 0x1e, false, false, false), 0, "packet");
    check(us_keyboard_character(0x6f, 0x35, true, false, false), u'/', "shift_divide");

    // Only Devanagari output switches to the US fallback; Latin and other
    // scripts keep the active layout's own mapping.
    check(devanagari_character(u'ब'), true, "devanagari_ba");
    check(devanagari_character(u'अ'), true, "devanagari_a");
    check(devanagari_character(u'\u097f'), true, "devanagari_last");
    check(devanagari_character(u'\u08ff'), false, "before_devanagari");
    check(devanagari_character(u'\u0980'), false, "after_devanagari");
    check(devanagari_character(u'a'), false, "latin");
    check(devanagari_character(u'ф'), false, "cyrillic");

    if (failures) return EXIT_FAILURE;
    std::printf("US keyboard layout: %d checks passed\n", checks);
    return EXIT_SUCCESS;
}
