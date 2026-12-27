#pragma once
// Reads one value of the flat JSON objects neptype_voice returns: {"status":"ok","code":0,...}.
#include <cstdlib>
#include <optional>
#include <string>

namespace neptype::voice {
namespace json {
inline void append(std::string& out, unsigned point) {
    if (point < 0x80) out.push_back(static_cast<char>(point));
    else if (point < 0x800) { out.push_back(static_cast<char>(0xc0 | (point >> 6))); out.push_back(static_cast<char>(0x80 | (point & 0x3f))); }
    else if (point < 0x10000) { out.push_back(static_cast<char>(0xe0 | (point >> 12))); out.push_back(static_cast<char>(0x80 | ((point >> 6) & 0x3f))); out.push_back(static_cast<char>(0x80 | (point & 0x3f))); }
    else { out.push_back(static_cast<char>(0xf0 | (point >> 18))); out.push_back(static_cast<char>(0x80 | ((point >> 12) & 0x3f))); out.push_back(static_cast<char>(0x80 | ((point >> 6) & 0x3f))); out.push_back(static_cast<char>(0x80 | (point & 0x3f))); }
}
// The string that starts at the quote at `at`; moves `at` past its closing quote.
inline std::optional<std::string> string_at(const std::string& text, std::size_t& at) {
    if (at >= text.size() || text[at] != '"') return std::nullopt;
    std::string out;
    unsigned high = 0;
    for (++at; at < text.size(); ++at) {
        const char ch = text[at];
        if (ch == '"') { ++at; return high ? std::nullopt : std::optional<std::string>(out); }
        if (ch != '\\') { if (high) return std::nullopt; out.push_back(ch); continue; }
        if (++at >= text.size()) return std::nullopt;
        if (text[at] == 'u') {
            if (at + 4 >= text.size()) return std::nullopt;
            unsigned value = 0;
            for (int i = 0; i < 4; ++i) {
                const char digit = text[++at];
                value <<= 4;
                if (digit >= '0' && digit <= '9') value |= static_cast<unsigned>(digit - '0');
                else if (digit >= 'a' && digit <= 'f') value |= static_cast<unsigned>(digit - 'a' + 10);
                else if (digit >= 'A' && digit <= 'F') value |= static_cast<unsigned>(digit - 'A' + 10);
                else return std::nullopt;
            }
            if (value >= 0xd800 && value <= 0xdbff) { if (high) return std::nullopt; high = value; continue; }
            if (value >= 0xdc00 && value <= 0xdfff) { if (!high) return std::nullopt; value = 0x10000 + ((high - 0xd800) << 10) + (value - 0xdc00); high = 0; }
            else if (high) return std::nullopt;
            append(out, value); continue;
        }
        if (high) return std::nullopt;
        switch (text[at]) {
        case 'n': out.push_back('\n'); break; case 't': out.push_back('\t'); break; case 'r': out.push_back('\r'); break;
        case 'b': out.push_back('\b'); break; case 'f': out.push_back('\f'); break;
        case '"': case '\\': case '/': out.push_back(text[at]); break;
        default: return std::nullopt;
        }
    }
    return std::nullopt;
}
// The position of the value of `key`, skipping keys that only appear inside other values.
inline std::optional<std::size_t> value_of(const std::string& object, const char* key) {
    const auto space = [&](std::size_t& at) { while (at < object.size() && (object[at] == ' ' || object[at] == '\n' || object[at] == '\r' || object[at] == '\t')) ++at; };
    std::size_t at = 0;
    space(at);
    if (at >= object.size() || object[at] != '{') return std::nullopt;
    for (++at; at < object.size();) {
        space(at);
        const auto name = string_at(object, at);
        if (!name) return std::nullopt;
        space(at);
        if (at >= object.size() || object[at] != ':') return std::nullopt;
        ++at; space(at);
        if (*name == key) return at;
        if (at < object.size() && object[at] == '"') { if (!string_at(object, at)) return std::nullopt; }
        else while (at < object.size() && object[at] != ',' && object[at] != '}') ++at;
        space(at);
        if (at >= object.size() || object[at] != ',') return std::nullopt;
        ++at;
    }
    return std::nullopt;
}
}
inline std::optional<std::string> json_string(const std::string& object, const char* key) {
    auto at = json::value_of(object, key);
    return at ? json::string_at(object, *at) : std::nullopt;
}
inline std::optional<long> json_number(const std::string& object, const char* key) {
    const auto at = json::value_of(object, key);
    if (!at) return std::nullopt;
    char* end = nullptr;
    const long value = std::strtol(object.c_str() + *at, &end, 10);
    return end == object.c_str() + *at ? std::nullopt : std::optional<long>(value);
}
}
