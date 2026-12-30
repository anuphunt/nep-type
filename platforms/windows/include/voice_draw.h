#pragma once
// Drawing shared by the indicator and the pad's practice screen: sizes at any scale, colours in
// light, dark and high contrast, buttons and the microphone. Sizes are pixels at 96 DPI.
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <algorithm>
#include <map>
#include <tuple>
#include <string>
using std::max;
using std::min;
#include <gdiplus.h>
#include "appearance.h"
#include "appearance_paint.h"

namespace neptype::voice::draw {
struct Colours {
    COLORREF surface, border, text, secondary, accent, on_accent, button, button_border, panel, glow;
    bool high_contrast = false;
    bool dark = false;
    COLORREF line, badge_bg, badge_text, halo_outer, halo_inner, primary, ring, faint;
    neptype::appearance::Palette palette{};
};
inline bool high_contrast() { return neptype::appearance::high_contrast_enabled(); }
inline Colours contrast_colours() {
    Colours c{};
    c.high_contrast = true;
    const auto window = GetSysColor(COLOR_WINDOW), text = GetSysColor(COLOR_WINDOWTEXT);
    c.palette = neptype::appearance::contrast_palette(window, text, GetSysColor(COLOR_HIGHLIGHT), GetSysColor(COLOR_HIGHLIGHTTEXT));
    c.surface = c.panel = c.button = c.glow = c.badge_bg = c.halo_outer = c.halo_inner = window;
    c.border = c.text = c.secondary = c.button_border = c.line = c.badge_text = text;
    c.faint = GetSysColor(COLOR_GRAYTEXT);
    c.accent = c.primary = GetSysColor(COLOR_HIGHLIGHT);
    c.ring = text;
    c.on_accent = GetSysColor(COLOR_HIGHLIGHTTEXT);
    return c;
}
inline Colours from_palette(const neptype::appearance::Palette& p) {
    Colours c{};
    c.palette = p;
    c.dark = p.is_dark;
    c.high_contrast = p.high_contrast;
    c.surface = p.background; c.panel = p.surface;
    c.border = p.line; c.line = p.line; c.text = p.ink; c.secondary = p.muted; c.faint = p.faint;
    c.accent = p.brand_blue; c.primary = p.brand_blue; c.on_accent = p.on_accent; c.ring = p.ring;
    c.button = p.chip_background; c.button_border = p.line_strength;
    c.glow = p.tint;
    c.badge_bg = p.is_dark ? p.tint_strength : p.tint;
    c.badge_text = p.is_dark ? p.ink : p.link;
    c.halo_outer = p.tint; c.halo_inner = p.tint_strength;
    return c;
}
// Follows the saved app appearance; high contrast overrides it while the preference stays saved.
inline Colours current_colours() {
    if (high_contrast()) return contrast_colours();
    const auto root = neptype::appearance::state_folder();
    return from_palette(neptype::appearance::load_state(root).palette);
}

inline bool installed(const wchar_t* face) {
    LOGFONTW wanted{}; wanted.lfCharSet = DEFAULT_CHARSET; wcsncpy_s(wanted.lfFaceName, face, _TRUNCATE);
    bool found = false;
    HDC dc = GetDC(nullptr);
    EnumFontFamiliesExW(dc, &wanted, [](const LOGFONTW*, const TEXTMETRICW*, DWORD, LPARAM value) -> int { *reinterpret_cast<bool*>(value) = true; return 0; }, reinterpret_cast<LPARAM>(&found), 0);
    ReleaseDC(nullptr, dc);
    return found;
}
class Fonts {
    std::map<std::tuple<int, int, bool>, HFONT> made_;
    UINT dpi_ = 96;
public:
    Fonts() = default;
    ~Fonts() { clear(); }
    Fonts(const Fonts&) = delete;
    Fonts& operator=(const Fonts&) = delete;
    void clear() { for (auto& [key, font] : made_) DeleteObject(font); made_.clear(); }
    void scale(UINT dpi) { if (dpi != dpi_) { clear(); dpi_ = dpi; } }
    HFONT get(int size, int weight = FW_NORMAL, bool nepali = false) {
        auto& font = made_[{size, weight, nepali}];
        if (!font) {
            LOGFONTW f{};
            f.lfHeight = -MulDiv(size, static_cast<int>(dpi_), 96); f.lfWeight = weight; f.lfCharSet = DEFAULT_CHARSET; f.lfQuality = CLEARTYPE_QUALITY;
            wcsncpy_s(f.lfFaceName, nepali && installed(L"Nirmala UI") ? L"Nirmala UI" : L"Segoe UI", _TRUNCATE);
            font = CreateFontIndirectW(&f);
        }
        return font;
    }
};
inline bool nepali(const std::wstring& text) { return std::any_of(text.begin(), text.end(), [](wchar_t ch) { return ch >= 0x0900 && ch <= 0x097f; }); }

inline void text(HDC dc, HFONT font, COLORREF colour, RECT area, const std::wstring& value, UINT format) {
    const auto old = SelectObject(dc, font);
    SetBkMode(dc, TRANSPARENT); SetTextColor(dc, colour);
    DrawTextW(dc, value.c_str(), static_cast<int>(value.size()), &area, format | DT_NOPREFIX);
    SelectObject(dc, old);
}
inline SIZE measure(HFONT font, const std::wstring& value, int width = 0) {
    HDC dc = GetDC(nullptr); const auto old = SelectObject(dc, font);
    RECT area{0, 0, width ? width : 32000, 0};
    DrawTextW(dc, value.c_str(), static_cast<int>(value.size()), &area, DT_CALCRECT | DT_NOPREFIX | (width ? DT_WORDBREAK : DT_SINGLELINE));
    SelectObject(dc, old); ReleaseDC(nullptr, dc);
    return {area.right, area.bottom};
}
inline void fill(HDC dc, const RECT& area, COLORREF colour) { HBRUSH brush = CreateSolidBrush(colour); FillRect(dc, &area, brush); DeleteObject(brush); }

inline Gdiplus::Color solid(COLORREF c) { return Gdiplus::Color(255, GetRValue(c), GetGValue(c), GetBValue(c)); }
class Canvas { // smooth shapes on a device context
    Gdiplus::Graphics g_;
    static HDC with(HDC dc) { neptype::appearance::ui::ensure_gdiplus(); return dc; }
public:
    explicit Canvas(HDC dc) : g_(with(dc)) { g_.SetSmoothingMode(Gdiplus::SmoothingModeAntiAlias); g_.SetPixelOffsetMode(Gdiplus::PixelOffsetModeHalf); }
    void box(float x, float y, float w, float h, float radius, const COLORREF* inside, const COLORREF* line, float thick = 1) {
        Gdiplus::GraphicsPath path;
        if (line) { x += thick / 2; y += thick / 2; w -= thick; h -= thick; }
        const float d = std::min({radius * 2, w, h});
        if (d <= 0) path.AddRectangle(Gdiplus::RectF(x, y, w, h));
        else { path.AddArc(x, y, d, d, 180, 90); path.AddArc(x + w - d, y, d, d, 270, 90); path.AddArc(x + w - d, y + h - d, d, d, 0, 90); path.AddArc(x, y + h - d, d, d, 90, 90); path.CloseFigure(); }
        if (inside) { Gdiplus::SolidBrush brush(solid(*inside)); g_.FillPath(&brush, &path); }
        if (line) { Gdiplus::Pen pen(solid(*line), thick); g_.DrawPath(&pen, &path); }
    }
    void circle(float x, float y, float radius, COLORREF colour) { Gdiplus::SolidBrush brush(solid(colour)); g_.FillEllipse(&brush, x - radius, y - radius, radius * 2, radius * 2); }
    void ring(float x, float y, float radius, COLORREF colour, float thick) { Gdiplus::Pen pen(solid(colour), thick); g_.DrawEllipse(&pen, x - radius, y - radius, radius * 2, radius * 2); }
    // The microphone of the drawings, on a 24 x 24 grid.
    void microphone(float x, float y, float size, COLORREF colour) {
        const float s = size / 24;
        Gdiplus::Pen pen(solid(colour), 1.8f * s); pen.SetStartCap(Gdiplus::LineCapRound); pen.SetEndCap(Gdiplus::LineCapRound);
        Gdiplus::GraphicsPath head; const float d = 6 * s, left = x + 9 * s, top = y + 3 * s, height = 11 * s;
        head.AddArc(left, top, d, d, 180, 180); head.AddArc(left, top + height - d, d, d, 0, 180); head.CloseFigure();
        g_.DrawPath(&pen, &head);
        g_.DrawArc(&pen, x + 5 * s, y + 4.5f * s, 14 * s, 14 * s, 0, 180);
        g_.DrawLine(&pen, x + 12 * s, y + 18.5f * s, x + 12 * s, y + 21 * s);
    }
};

inline int px(int size, UINT dpi) { return MulDiv(size, static_cast<int>(dpi), 96); }

// An owner-drawn push button.
inline void button(const DRAWITEMSTRUCT& item, const std::wstring& label, HFONT font, const Colours& c, UINT dpi, bool primary) {
    const RECT r = item.rcItem;
    const bool down = item.itemState & ODS_SELECTED, off = item.itemState & ODS_DISABLED;
    const bool focused = (item.itemState & ODS_FOCUS) && !(item.itemState & ODS_NOFOCUSRECT);
    const auto one = static_cast<float>(dpi) / 96;
    fill(item.hDC, r, c.surface);
    const auto inside = primary || (down && c.high_contrast) ? c.accent : c.button, line = primary ? c.accent : c.button_border;
    RECT face = r;
    if (focused) InflateRect(&face, -px(4, dpi), -px(4, dpi));
    {
        Canvas canvas(item.hDC);
        canvas.box(static_cast<float>(face.left), static_cast<float>(face.top),
                   static_cast<float>(face.right - face.left), static_cast<float>(face.bottom - face.top),
                   4 * one, &inside, &line, one);
    }
    RECT area = r;
    if (down) OffsetRect(&area, 0, px(1, dpi));
    text(item.hDC, font, off ? c.faint : primary || (down && c.high_contrast) ? c.on_accent : c.text, area, label, DT_CENTER | DT_VCENTER | DT_SINGLELINE);
    if (focused) {
        Canvas canvas(item.hDC);
        const auto thick = static_cast<float>(std::max(1, px(2, dpi)));
        canvas.box(static_cast<float>(r.left), static_cast<float>(r.top),
                   static_cast<float>(r.right - r.left), static_cast<float>(r.bottom - r.top),
                   4 * one, nullptr, &c.ring, thick);
    }
}
}
