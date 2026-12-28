#pragma once
#include "../../../shared/cpp/engine.hpp"
#include "keyboard_session.h"
#include <algorithm>
#include <map>

namespace neptype {
inline std::u16string keyboard_utf16(const std::string& input) {
    std::u16string out;
    for (std::size_t i = 0; i < input.size();) {
        auto byte = static_cast<unsigned char>(input[i++]);
        char32_t point = byte; unsigned extra = 0; char32_t minimum = 0;
        if (byte >= 0xc2 && byte <= 0xdf) { point = byte & 0x1f; extra = 1; minimum = 0x80; }
        else if (byte >= 0xe0 && byte <= 0xef) { point = byte & 0x0f; extra = 2; minimum = 0x800; }
        else if (byte >= 0xf0 && byte <= 0xf4) { point = byte & 7; extra = 3; minimum = 0x10000; }
        else if (byte >= 0x80) throw std::runtime_error("Invalid UTF-8");
        while (extra--) {
            if (i == input.size()) throw std::runtime_error("Truncated UTF-8");
            auto next = static_cast<unsigned char>(input[i++]);
            if ((next & 0xc0) != 0x80) throw std::runtime_error("Invalid UTF-8 continuation");
            point = (point << 6) | (next & 0x3f);
        }
        if (point < minimum || point > 0x10ffff || (point >= 0xd800 && point <= 0xdfff)) throw std::runtime_error("Invalid Unicode scalar");
        if (point <= 0xffff) out.push_back(static_cast<char16_t>(point));
        else { point -= 0x10000; out.push_back(static_cast<char16_t>(0xd800 + (point >> 10))); out.push_back(static_cast<char16_t>(0xdc00 + (point & 0x3ff))); }
    }
    return out;
}
inline std::string keyboard_utf8(const std::u16string& input) {
    std::string out;
    for (std::size_t i = 0; i < input.size(); ++i) {
        char32_t point = input[i];
        if (point >= 0xd800 && point <= 0xdfff) {
            if (point > 0xdbff || i + 1 == input.size() || input[i + 1] < 0xdc00 || input[i + 1] > 0xdfff) throw std::runtime_error("Invalid UTF-16");
            point = 0x10000 + ((point - 0xd800) << 10) + (input[++i] - 0xdc00);
        }
        if (point < 0x80) out.push_back(static_cast<char>(point));
        else if (point < 0x800) { out.push_back(static_cast<char>(0xc0 | (point >> 6))); out.push_back(static_cast<char>(0x80 | (point & 0x3f))); }
        else if (point < 0x10000) { out.push_back(static_cast<char>(0xe0 | (point >> 12))); out.push_back(static_cast<char>(0x80 | ((point >> 6) & 0x3f))); out.push_back(static_cast<char>(0x80 | (point & 0x3f))); }
        else { out.push_back(static_cast<char>(0xf0 | (point >> 18))); out.push_back(static_cast<char>(0x80 | ((point >> 12) & 0x3f))); out.push_back(static_cast<char>(0x80 | ((point >> 6) & 0x3f))); out.push_back(static_cast<char>(0x80 | (point & 0x3f))); }
    }
    return out;
}
// The word the caret touches. typed holds the Roman typed for words this session.
inline std::optional<TouchedWord> keyboard_touched(Engine& engine, const std::u16string& before, const std::u16string& after,
                                                   const std::map<std::u16string, std::u16string>& typed) {
    const auto left = keyboard_utf8(before), right = keyboard_utf8(after);
    auto found = engine.touched_word(left, right, "");
    if (found.token.empty()) return std::nullopt;
    const auto known = typed.find(keyboard_utf16(found.output));
    if (known != typed.end()) found = engine.touched_word(left, right, keyboard_utf8(known->second));
    TouchedWord word;
    const auto text = keyboard_utf16(found.output);
    const auto at = static_cast<std::size_t>(found.start);
    if (found.start < 0 || at > text.size()) return std::nullopt;
    word.before = text.substr(0, at); word.after = text.substr(at);
    word.roman = keyboard_utf16(found.token);
    word.editable = found.length >= 0;
    word.tail = word.editable ? static_cast<std::size_t>(found.length) : 0;
    if (word.tail > word.roman.size()) return std::nullopt;
    return word;
}
// What a full stop typed after before is written as; nothing where it stays one.
inline std::optional<StopChoice> keyboard_full_stop(Engine& engine, const std::u16string& before, int mode) {
    const auto found = engine.full_stop(keyboard_utf8(before), mode);
    if (found.candidates.size() != 2) return std::nullopt;
    StopChoice stop;
    for (const auto& mark : found.candidates) stop.marks.push_back(keyboard_utf16(mark));
    if (found.length == 1 && !before.empty()) stop.space = before.substr(before.size() - 1);
    return stop;
}
// A dictated phrase as it is written between before and after; heard: the transcript's own words,
// when the engine changed one.
struct VoiceText { std::u16string output; std::optional<std::u16string> heard; };
inline VoiceText keyboard_voice(Engine& engine, const std::string& raw, std::u16string before, std::u16string after, int mode, std::uint32_t flags) {
    // A read of the document can cut a character in two.
    if (!before.empty() && before.front() >= 0xdc00 && before.front() <= 0xdfff) before.erase(0, 1);
    if (!after.empty() && after.back() >= 0xd800 && after.back() <= 0xdbff) after.pop_back();
    const auto readable = [](const std::u16string& text) { try { auto value = keyboard_utf8(text); return value.find('\0') == std::string::npos ? value : std::string(); } catch (const std::exception&) { return std::string(); } };
    const auto found = engine.voice_text(raw, readable(before), readable(after), mode, flags);
    VoiceText text;
    text.output = keyboard_utf16(found.output);
    if (!found.candidates.empty() && found.candidates.front() != found.output) text.heard = keyboard_utf16(found.candidates.front());
    return text;
}
inline std::vector<std::u16string> keyboard_continued(Engine& engine, const TouchedWord& word, const std::u16string& roman, int mode) {
    std::vector<std::u16string> values;
    for (const auto& value : engine.continued_candidates(keyboard_utf8(word.before + word.after), keyboard_utf8(word.roman), keyboard_utf8(roman), mode)) {
        if (values.size() >= 12) break;
        values.push_back(keyboard_utf16(value));
    }
    return values;
}
inline std::vector<std::u16string> keyboard_candidates(Engine& engine, const std::u16string& token, int mode) {
    if (token.size() > 128 || std::any_of(token.begin(), token.end(), [](char16_t ch) { return ch < 33 || ch > 126; })) throw std::runtime_error("Invalid keyboard token");
    std::string source;
    source.reserve(token.size());
    for (auto ch : token) source.push_back(static_cast<char>(ch)); // validated ASCII above
    // A document has no choices for a full stop on its own; the engine's keyboard choices do.
    if (token == u".") {
        std::vector<std::u16string> marks;
        for (const auto& mark : engine.candidates(source, mode)) marks.push_back(keyboard_utf16(mark));
        return marks;
    }
    // The ABI's document handle intentionally remembers pad choices. Keyboard
    // candidate enumeration must not make the last enumerated choice become
    // the next word's default, even for identical consecutive words.
    engine.document("", mode, 0);
    const auto document = engine.document(source, mode, static_cast<int32_t>(token.size()));
    std::vector<std::u16string> values;
    if (!document.output.empty()) values.push_back(keyboard_utf16(document.output));
    for (const auto& candidate : document.candidates) {
        if (values.size() >= 12) break;  // the window shows 4, or 9 after PgDn
        const auto chosen = engine.document(source, mode, static_cast<int32_t>(token.size()), candidate.c_str());
        auto text = keyboard_utf16(chosen.output);
        if (!text.empty() && std::find(values.begin(), values.end(), text) == values.end()) values.push_back(std::move(text));
    }
    engine.document("", mode, 0);
    return values;
}
}
