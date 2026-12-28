#pragma once
#include "../../../shared/include/neptype_engine.h"
#include <cstdint>

namespace neptype::voice {
// The `flags` of neptype_engine_voice_text.
constexpr std::uint32_t voice_flags(bool english_words, bool digits, bool nepali_digits, bool purnabiram_space = false) {
    return (english_words ? NEPTYPE_VOICE_LOANWORDS : 0) | (digits ? NEPTYPE_VOICE_DIGITS : 0) | (nepali_digits ? NEPTYPE_VOICE_NEPALI_DIGITS : 0) |
        (purnabiram_space ? NEPTYPE_VOICE_PURNABIRAM_SPACE : 0);
}
}
