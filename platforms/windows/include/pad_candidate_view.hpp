#pragma once
#include <algorithm>
#include <string>
#include <vector>
#include <cstdint>
#include <string>

namespace neptype {
// Most choices the pad row shows at once: Ctrl+1 to Ctrl+9.
constexpr std::size_t kMaxPadCandidates = 9;

// Picks the choices that fit a row of `available` width, in engine order.
// `widths[i]` is the button width for `values[i]`. The original Roman word is
// always kept: its width and slot are reserved until it is placed. At least one
// choice is shown even when the row is too narrow (its button truncates).
inline std::vector<std::string> visible_pad_candidates(const std::vector<std::string>& values,
        const std::string& original, const std::vector<int>& widths, int available, int spacing = 6) {
    const auto at = std::find(values.begin(), values.end(), original);
    const bool hasOriginal = at != values.end();
    const int originalWidth = hasOriginal && widths.size() == values.size()
        ? widths[static_cast<std::size_t>(at - values.begin())] : 0;
    std::vector<std::string> shown;
    bool placed = false;
    int used = 0;
    for (std::size_t i = 0; i < values.size() && i < widths.size(); ++i) {
        const bool isOriginal = values[i] == original;
        const bool reserve = hasOriginal && !placed && !isOriginal;
        if (shown.size() + (reserve ? 1 : 0) >= kMaxPadCandidates) break;
        const int gap = shown.empty() ? 0 : spacing;
        const int need = used + gap + widths[i] + (reserve ? spacing + originalWidth : 0);
        if (need > available && !shown.empty()) break;
        if (need > available && reserve) break; // the original alone goes first
        shown.push_back(values[i]); used += gap + widths[i];
        placed = placed || isOriginal;
    }
    if (hasOriginal && !placed) shown.push_back(original);
    if (shown.empty() && !values.empty()) shown.push_back(values.front());
    return shown;
}

// The displayed row belongs to one completed document request and selection.
// Text equality alone cannot detect a caret move within an unchanged document.
struct PadCandidateView {
    uint64_t generation = 0;
    std::wstring source;
    uint32_t selectionStart = 0, selectionEnd = 0;
    int32_t tokenStart = -1, tokenLength = 0;
    bool ready = false;

    bool matches(uint64_t currentGeneration, const std::wstring& text,
                 uint32_t start, uint32_t end) const {
        return ready && generation == currentGeneration && source == text
            && start == selectionStart && end == selectionEnd
            && tokenStart >= 0 && tokenLength > 0
            && start >= static_cast<uint32_t>(tokenStart)
            && end >= start
            && static_cast<uint64_t>(end) <= static_cast<uint64_t>(tokenStart) + tokenLength;
    }
};
}
