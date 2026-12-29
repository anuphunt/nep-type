#pragma once
#include <cstdint>

namespace neptype {
// A fixed US QWERTY layout for Roman Nepali typing when the active Windows
// keyboard layout produces Devanagari (for example the built-in Nepali layout
// 00000461, which turns the same virtual keys into Devanagari letters and
// signs). NepType reads physical US keys instead, so its Roman input does not
// depend on which Nepali layout Windows has loaded. All other layouts keep
// their own key map in live_service.cpp.
//
// `scan_code` is the PC scan code from the key message (bits 16-23 of lParam).
// It maps a physical key back to its US virtual key when another layout has
// assigned a different virtual key. Virtual keys without a known scan code
// (for example synthetic keys) are translated directly.
inline bool devanagari_character(char16_t character) {
    return character >= 0x0900 && character <= 0x097f;
}

inline std::uint32_t us_keyboard_virtual_key(std::uint32_t virtual_key, std::uint32_t scan_code) {
    // Media keys, the numpad and injected text (VK_PACKET) can share a scan
    // code with a letter, so only keys that type text use the scan code.
    const bool typing_key = (virtual_key >= 'A' && virtual_key <= 'Z') ||
        (virtual_key >= '0' && virtual_key <= '9') || virtual_key == 0x20 ||
        (virtual_key >= 0xba && virtual_key <= 0xc0) || (virtual_key >= 0xdb && virtual_key <= 0xdf);
    if (!typing_key) return virtual_key;
    switch (scan_code) {
    // Top number row.
    case 0x02: return '1'; case 0x03: return '2'; case 0x04: return '3';
    case 0x05: return '4'; case 0x06: return '5'; case 0x07: return '6';
    case 0x08: return '7'; case 0x09: return '8'; case 0x0a: return '9';
    case 0x0b: return '0';
    case 0x0c: return 0xbd; // VK_OEM_MINUS
    case 0x0d: return 0xbb; // VK_OEM_PLUS
    // QWERTY row.
    case 0x10: return 'Q'; case 0x11: return 'W'; case 0x12: return 'E';
    case 0x13: return 'R'; case 0x14: return 'T'; case 0x15: return 'Y';
    case 0x16: return 'U'; case 0x17: return 'I'; case 0x18: return 'O';
    case 0x19: return 'P';
    case 0x1a: return 0xdb; // VK_OEM_4
    case 0x1b: return 0xdd; // VK_OEM_6
    // ASDF row.
    case 0x1e: return 'A'; case 0x1f: return 'S'; case 0x20: return 'D';
    case 0x21: return 'F'; case 0x22: return 'G'; case 0x23: return 'H';
    case 0x24: return 'J'; case 0x25: return 'K'; case 0x26: return 'L';
    case 0x27: return 0xba; // VK_OEM_1
    case 0x28: return 0xde; // VK_OEM_7
    case 0x29: return 0xc0; // VK_OEM_3
    // ZXCV row.
    case 0x2b: return 0xdc; // VK_OEM_5
    case 0x2c: return 'Z'; case 0x2d: return 'X'; case 0x2e: return 'C';
    case 0x2f: return 'V'; case 0x30: return 'B'; case 0x31: return 'N';
    case 0x32: return 'M';
    case 0x33: return 0xbc; // VK_OEM_COMMA
    case 0x34: return 0xbe; // VK_OEM_PERIOD
    case 0x35: return 0xbf; // VK_OEM_2
    case 0x39: return 0x20; // space
    default: return virtual_key;
    }
}

// The US character for a key, or 0 when the key does not type one. Space is
// returned as u' ' like ToUnicodeEx; the keyboard ignores it as ordinary text.
inline char16_t us_keyboard_character(std::uint32_t virtual_key, std::uint32_t scan_code,
                                      bool shift, bool caps_lock, bool num_lock) {
    const auto key = us_keyboard_virtual_key(virtual_key, scan_code);
    if (key >= 'A' && key <= 'Z') {
        const bool upper = shift != caps_lock;
        return static_cast<char16_t>((upper ? 'A' : 'a') + (key - 'A'));
    }
    if (key >= '0' && key <= '9') {
        if (!shift) return static_cast<char16_t>(key);
        static constexpr char16_t shifted[] = u")!@#$%^&*(";
        return shifted[key - '0'];
    }
    switch (key) {
    case 0x20: return u' ';
    case 0xba: return shift ? u':' : u';';   // VK_OEM_1
    case 0xbb: return shift ? u'+' : u'=';   // VK_OEM_PLUS
    case 0xbc: return shift ? u'<' : u',';   // VK_OEM_COMMA
    case 0xbd: return shift ? u'_' : u'-';   // VK_OEM_MINUS
    case 0xbe: return shift ? u'>' : u'.';   // VK_OEM_PERIOD
    case 0xbf: return shift ? u'?' : u'/';   // VK_OEM_2
    case 0xc0: return shift ? u'~' : u'`';   // VK_OEM_3
    case 0xdb: return shift ? u'{' : u'[';   // VK_OEM_4
    case 0xdc: return shift ? u'|' : u'\\';  // VK_OEM_5
    case 0xdd: return shift ? u'}' : u']';   // VK_OEM_6
    case 0xde: return shift ? u'"' : u'\'';  // VK_OEM_7
    // Numpad digits need Num Lock; the operators work either way.
    case 0x60: return num_lock ? u'0' : 0;   // VK_NUMPAD0
    case 0x61: return num_lock ? u'1' : 0;   // VK_NUMPAD1
    case 0x62: return num_lock ? u'2' : 0;   // VK_NUMPAD2
    case 0x63: return num_lock ? u'3' : 0;   // VK_NUMPAD3
    case 0x64: return num_lock ? u'4' : 0;   // VK_NUMPAD4
    case 0x65: return num_lock ? u'5' : 0;   // VK_NUMPAD5
    case 0x66: return num_lock ? u'6' : 0;   // VK_NUMPAD6
    case 0x67: return num_lock ? u'7' : 0;   // VK_NUMPAD7
    case 0x68: return num_lock ? u'8' : 0;   // VK_NUMPAD8
    case 0x69: return num_lock ? u'9' : 0;   // VK_NUMPAD9
    case 0x6a: return u'*';                  // VK_MULTIPLY
    case 0x6b: return u'+';                  // VK_ADD
    case 0x6d: return u'-';                  // VK_SUBTRACT
    case 0x6e: return num_lock ? u'.' : 0;   // VK_DECIMAL
    case 0x6f: return u'/';                  // VK_DIVIDE
    default: return 0;
    }
}
}
