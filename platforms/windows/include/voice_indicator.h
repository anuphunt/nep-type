#pragma once
// What the indicator says for a state, and where it goes. The window is voice/voice_window.cpp.
#include "voice_desk.h"
#include "voice_strings.h"

namespace neptype::voice {
struct Words {
    std::wstring hint;                 // listening: how it ends
    std::wstring title, detail, footnote; // footnote: the model and the error code, for a bug report
    std::wstring spoken;               // for a screen reader, when it says more than the title
    bool ask = false, stop = false, cancel = false, settings = false, close = false;
};
inline Words indicator_words(const View& view, const std::wstring& model) {
    Words w;
    switch (view.face) {
    case View::Face::hidden: break;
    case View::Face::asking:
        w.title = text::ask_title; w.detail = text::ask_text; w.footnote = model; w.ask = true;
        w.spoken = w.title + L" " + w.detail + L" " + text::turn_on + L", " + text::decline;
        break;
    case View::Face::listening: w.title = text::now_listening; w.stop = w.cancel = true;
        // The practice screen says it itself.
        w.spoken = L"NepType is listening";
        if (!view.practice) { w.hint = text::how_to_finish; w.spoken += L". " + w.hint + L". " + text::how_to_cancel; }
        break;
    case View::Face::finishing: w.title = text::now_writing; w.spoken = L"NepType stopped listening"; w.cancel = true; break;
    case View::Face::notice:
        w.title = text::not_available;
        if (view.stopping) { w.title = text::still_stopping; break; }
        switch (view.reason) {
        case Reason::nothing_heard: w.title = text::nothing_heard; break;
        case Reason::length_limit: w.title = text::length_limit; break;
        case Reason::time_limit: w.title = text::time_limit; break;
        case Reason::device_lost: w.title = text::mic_lost_title; w.detail = text::mic_lost_tip; break;
        case Reason::no_microphone: w.title = text::no_mic_title; w.detail = text::no_mic_tip; break;
        case Reason::microphone_busy: w.title = text::mic_busy_title; w.detail = text::mic_busy_tip; break;
        case Reason::no_sound: w.title = text::no_sound_title; w.detail = text::no_sound_tip; break;
        case Reason::low_memory: w.title = text::low_memory_title; w.detail = text::low_memory_tip; break;
        case Reason::access_off: w.title = text::mic_off_title; w.detail = text::mic_off_text_windows; w.settings = w.close = true; break;
        default:
            if (view.code == kNoProcessor || view.code == NEPTYPE_VOICE_UNSUPPORTED) w.title = text::not_supported;
            w.footnote = model; w.close = true;
            if (view.code) w.footnote = L"Error " + std::to_wstring(view.code) + (model.empty() ? L"" : L" · " + model);
        }
    }
    if (w.spoken.empty()) w.spoken = w.detail.empty() ? w.title : w.title + L". " + w.detail;
    return w;
}

// Inside `work`, off the line of the caret and off the transcript choice. For a practice `avoid` is
// the whole practice window; when nothing else fits, its heading is what may be covered.
inline Rect place_indicator(int width, int height, const Rect& avoid, const Rect& choice, const Rect& work, bool practice, int gap) {
    const auto at = [&](int x, int y) {
        x = std::max(work.left, std::min(x, work.right - width)); y = std::max(work.top, std::min(y, work.bottom - height));
        return Rect{x, y, x + width, y + height};
    };
    if (avoid.empty()) return at((work.left + work.right - width) / 2, work.bottom - height - 4 * gap);
    Rect line = avoid;
    if (!practice) { line.left = work.left; line.right = work.right; }
    const auto meets = [](const Rect& a, const Rect& b) { return !b.empty() && a.left < b.right && b.left < a.right && a.top < b.bottom && b.top < a.bottom; };
    const int x = practice ? (avoid.left + avoid.right - width) / 2 : avoid.left;
    std::vector<Rect> places{at(x, avoid.bottom + gap)};
    if (!choice.empty()) places.push_back(at(x, choice.bottom + gap));
    places.push_back(at(x, avoid.top - gap - height));
    if (!choice.empty()) {
        places.push_back(at(x, choice.top - gap - height));
        for (const int y : {avoid.bottom + gap, avoid.top - gap - height}) { places.push_back(at(choice.right + gap, y)); places.push_back(at(choice.left - gap - width, y)); }
    }
    for (const auto& place : places) if (!meets(place, line) && !meets(place, choice)) return place;
    if (practice) return at(x, avoid.top);
    // A screen with no such place: beside the caret rather than over it.
    for (const auto& place : {at(avoid.right + gap, avoid.top), at(avoid.left - gap - width, avoid.top)}) if (!meets(place, avoid) && !meets(place, choice)) return place;
    return places.front();
}
}
