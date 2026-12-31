#pragma once
#include <algorithm>
#include <cstdint>
#include <optional>
#include <string>
#include <vector>

// The "Wrong word?" form on neptype.com, with the word filled in. The details
// go after #, which a browser never sends to the website, and nothing is sent
// until the person presses Send there.
namespace neptype::report {
struct Word {
    std::string typed, gave, sentence; // the form leaves the sentence out until the person adds it
    std::vector<std::string> choices;
};

// words: the revision of the word fixes the pad uses. Sent only with a word: without one, the word
// may have gone wrong in another app, which can use other words.
inline std::string link(const Word& word, int32_t mode, const std::string& version, std::optional<int64_t> words = std::nullopt) {
    std::string out = "https://neptype.com/report/#platform=windows";
    const auto add = [&](const char* name, const std::string& value) {
        if (value.empty()) return;
        out += '&'; out += name; out += '=';
        for (const unsigned char c : value) {
            const bool plain = (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9')
                || c == '-' || c == '.' || c == '_' || c == '~';
            if (plain) out += static_cast<char>(c);
            else { out += '%'; out += "0123456789ABCDEF"[c >> 4]; out += "0123456789ABCDEF"[c & 15]; }
        }
    };
    add("mode", mode == 2 ? "all" : "mixed"); add("version", version);
    if (words && !word.typed.empty()) add("words", std::to_string(*words));
    add("typed", word.typed); add("gave", word.gave);
    int added = 0;
    for (const auto& choice : word.choices)
        if (choice != word.typed && choice != word.gave && added++ < 5) add("choice", choice);
    const auto withoutSentence = out;
    add("sentence", word.sentence);
    return out.size() <= 2000 ? out : withoutSentence; // Windows opens links up to 2083 characters
}

// The sentence around a word, so a long draft is never offered whole. Empty when it is too long to send.
inline std::wstring sentence(const std::wstring& text, std::size_t start, std::size_t length) {
    const auto ends = [&](std::size_t i) {
        return text[i] == L'।' || text[i] == L'?' || text[i] == L'!' || text[i] == L'\n' || text[i] == L'\r'
            || (text[i] == L'.' && (i + 1 == text.size() || text[i + 1] == L' ' || text[i + 1] == L'\r' || text[i + 1] == L'\n'));
    };
    if (start > text.size()) return {};
    std::size_t from = start, to = std::min(text.size(), start + length);
    while (from > 0 && !ends(from - 1)) --from;
    while (to < text.size() && !ends(to)) ++to;
    while (from < to && (text[from] == L' ' || text[from] == L'\t')) ++from;
    while (to > from && (text[to - 1] == L' ' || text[to - 1] == L'\t')) --to;
    return to - from <= 300 ? text.substr(from, to - from) : std::wstring{};
}

// What the result shows for the typed word at `start`, and the Nepali sentence
// around it. The engine does not map words, but the result keeps every space,
// so the word sits between the same spaces in both.
struct Shown { std::wstring gave, sentence; };
inline Shown shown(const std::wstring& source, std::size_t start, const std::wstring& output,
                   const std::vector<std::wstring>& choices) {
    const auto space = [](wchar_t c) { return c == L' ' || c == L'\t' || c == L'\r' || c == L'\n'; };
    std::size_t spaces = 0, from = 0;
    for (std::size_t i = 0; i < start && i < source.size(); ++i) spaces += space(source[i]);
    while (spaces > 0 && from < output.size()) spaces -= space(output[from++]);
    std::size_t to = from;
    while (to < output.size() && !space(output[to])) ++to;
    const auto piece = output.substr(from, to - from);
    std::wstring gave;
    for (const auto& choice : choices)
        if (choice.size() > gave.size() && piece.find(choice) != std::wstring::npos) gave = choice;
    if (gave.empty()) return {choices.empty() ? std::wstring{} : choices.front(), {}};
    return {gave, sentence(output, from + piece.find(gave), gave.size())};
}
}
