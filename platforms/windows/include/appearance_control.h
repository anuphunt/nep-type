#pragma once
// Native three-part Light / System / Dark control for the Windows typing pad header.
// Drawn from the nepali-theme-toggle reference (MIT, 2026 Sanam Pakuwal):
// visual size 32 px, track 3:1, pill 0.8333 em with 0.125 em inset, glyphs
// 0.48 em, 450 ms cubic-bezier(.22, 1, .36, 1) slide and sun/moon cross-fade.
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include "appearance_paint.h"
#include "appearance_accessibility.h"
#include <windows.h>
#include <gdiplus.h>
#include <algorithm>
#include <atomic>
#include <cmath>
#include <cctype>
#include <functional>
#include <string>
#include <vector>

namespace neptype::appearance::ui {

inline double flag_ease(double t) {
    const double x = std::clamp(t, 0.0, 1.0);
    double guess = x;
    for (int i = 0; i < 8; ++i) {
        const double bx = 3 * (1 - guess) * (1 - guess) * guess * 0.22 + 3 * (1 - guess) * guess * guess * 0.36 + guess * guess * guess;
        const double dx = 3 * (1 - guess) * (1 - guess) * 0.22 + 6 * (1 - guess) * guess * (0.36 - 0.22) + 3 * guess * guess * (1 - 0.36);
        if (std::fabs(bx - x) < 0.0001 || dx == 0) break;
        guess -= (bx - x) / dx;
    }
    const double u = std::clamp(guess, 0.0, 1.0);
    return 3 * (1 - u) * (1 - u) * u + 3 * (1 - u) * u * u + u * u * u;
}

inline Colour blend(Colour a, Colour b, double t) {
    const double k = std::clamp(t, 0.0, 1.0);
    const auto channel = [k](unsigned from, unsigned to) {
        const double value = static_cast<double>(from) + (static_cast<double>(to) - static_cast<double>(from)) * k;
        return static_cast<unsigned>(std::lround(std::clamp(value, 0.0, 255.0)));
    };
    return color(channel(red(a), red(b)), channel(green(a), green(b)), channel(blue(a), blue(b)));
}
inline void rounded(Gdiplus::GraphicsPath& path, float x, float y, float w, float h, float radius) {
    const float d = std::min({radius * 2, w, h});
    if (d <= 0) { path.AddRectangle(Gdiplus::RectF(x, y, w, h)); return; }
    path.AddArc(x, y, d, d, 180, 90);
    path.AddArc(x + w - d, y, d, d, 270, 90);
    path.AddArc(x + w - d, y + h - d, d, d, 0, 90);
    path.AddArc(x, y + h - d, d, d, 90, 90);
    path.CloseFigure();
}

// The reference SVG path grammar used by the three glyphs: M, L, A and Z.
struct GlyphPath {
    struct Command { char code; std::vector<float> numbers; };
    std::vector<Command> commands;
};
inline GlyphPath parse_glyph(const char* text) {
    GlyphPath out;
    const std::string s(text);
    std::size_t i = 0;
    while (i < s.size()) {
        const char ch = s[i];
        if (ch == ' ' || ch == '\n' || ch == '\r' || ch == '\t') { ++i; continue; }
        if ((ch >= 'A' && ch <= 'Z') || (ch >= 'a' && ch <= 'z')) {
            out.commands.push_back({ch, {}});
            ++i;
            continue;
        }
        std::size_t end = i;
        if (s[end] == '-' || s[end] == '+') ++end;
        while (end < s.size() && ((s[end] >= '0' && s[end] <= '9') || s[end] == '.')) ++end;
        if (end == i) { ++i; continue; }
        if (out.commands.empty()) { ++i; continue; }
        out.commands.back().numbers.push_back(std::strtof(s.substr(i, end - i).c_str(), nullptr));
        i = end;
    }
    return out;
}

inline void add_glyph_path(Gdiplus::GraphicsPath& path, const GlyphPath& glyph, float scale, float ox, float oy) {
    float x = 0, y = 0, sx = 0, sy = 0;
    for (const auto& command : glyph.commands) {
        const auto& n = command.numbers;
        std::size_t i = 0;
        const char code = static_cast<char>(std::toupper(static_cast<unsigned char>(command.code)));
        if (code == 'M' && i + 1 < n.size()) {
            x = n[i++]; y = n[i++]; sx = x; sy = y;
            path.StartFigure();
            path.AddLine(ox + x * scale, oy + y * scale, ox + x * scale, oy + y * scale);
            // A following pair after M behaves as L in this small grammar.
            while (i + 1 < n.size()) { x = n[i++]; y = n[i++]; path.AddLine(ox + x * scale, oy + y * scale, ox + x * scale, oy + y * scale); }
        } else if (code == 'L') {
            while (i + 1 < n.size()) {
                const float nx = n[i++], ny = n[i++];
                path.AddLine(ox + x * scale, oy + y * scale, ox + nx * scale, oy + ny * scale);
                x = nx; y = ny;
            }
        } else if (code == 'A' && i + 6 < n.size()) {
            const float rxIn = n[i++], ryIn = n[i++], rotation = n[i++];
            const bool large = n[i++] != 0, sweep = n[i++] != 0;
            const float ex = n[i++], ey = n[i++];
            const float phi = rotation * 3.14159265358979323846f / 180.0f;
            const float cosPhi = std::cos(phi), sinPhi = std::sin(phi);
            float rx = std::fabs(rxIn), ry = std::fabs(ryIn);
            const float dx = (x - ex) / 2, dy = (y - ey) / 2;
            const float x1p = cosPhi * dx + sinPhi * dy, y1p = -sinPhi * dx + cosPhi * dy;
            const float lambda = x1p * x1p / (rx * rx) + y1p * y1p / (ry * ry);
            if (lambda > 1) { const float f = std::sqrt(lambda); rx *= f; ry *= f; }
            const float rx2 = rx * rx, ry2 = ry * ry, x1p2 = x1p * x1p, y1p2 = y1p * y1p;
            const float numerator = std::max(0.0f, rx2 * ry2 - rx2 * y1p2 - ry2 * x1p2);
            const float denominator = rx2 * y1p2 + ry2 * x1p2;
            const float coefficient = (large == sweep ? -1.0f : 1.0f) * std::sqrt(denominator <= 0 ? 0.0f : numerator / denominator);
            const float cxp = coefficient * rx * y1p / ry, cyp = -coefficient * ry * x1p / rx;
            const float cx = cosPhi * cxp - sinPhi * cyp + (x + ex) / 2;
            const float cy = sinPhi * cxp + cosPhi * cyp + (y + ey) / 2;
            const auto angle = [](float ux, float uy, float vx, float vy) { return std::atan2(ux * vy - uy * vx, ux * vx + uy * vy); };
            const float ux = (x1p - cxp) / rx, uy = (y1p - cyp) / ry;
            const float vx = (-x1p - cxp) / rx, vy = (-y1p - cyp) / ry;
            const float theta1 = angle(1, 0, ux, uy);
            float delta = angle(ux, uy, vx, vy);
            if (!sweep && delta > 0) delta -= 2 * 3.14159265358979323846f;
            if (sweep && delta < 0) delta += 2 * 3.14159265358979323846f;
            constexpr int steps = 24;
            for (int k = 1; k <= steps; ++k) {
                const float t = theta1 + delta * static_cast<float>(k) / steps;
                const float px = cx + rx * std::cos(t) * cosPhi - ry * std::sin(t) * sinPhi;
                const float py = cy + rx * std::cos(t) * sinPhi + ry * std::sin(t) * cosPhi;
                path.AddLine(ox + x * scale, oy + y * scale, ox + px * scale, oy + py * scale);
                x = px; y = py;
            }
            x = ex; y = ey;
        } else if (code == 'Z') {
            path.CloseFigure(); x = sx; y = sy;
        }
    }
}

struct Glyphs {
    GlyphPath sun_rays, moon_crescent, moon_rays, system_half;
    Glyphs()
        : sun_rays(parse_glyph("M2.108 7.866L0 12.84L-2.108 7.866ZM-2.108 7.866L-6.42 11.12L-5.758 5.758ZM-5.758 5.758L-11.12 6.42L-7.866 2.108ZM-7.866 2.108L-12.84 0L-7.866-2.108ZM-7.866-2.108L-11.12-6.42L-5.758-5.758ZM-5.758-5.758L-6.42-11.12L-2.108-7.866ZM-2.108-7.866L0-12.84L2.108-7.866ZM2.108-7.866L6.42-11.12L5.758-5.758ZM5.758-5.758L11.12-6.42L7.866-2.108ZM7.866-2.108L12.84 0L7.866 2.108ZM7.866 2.108L11.12 6.42L5.758 5.758ZM5.758 5.758L6.42 11.12L2.108 7.866Z")),
          moon_crescent(parse_glyph("M-11.95 23.483A12.84 12.84 0 0 0 11.95 23.483A11.95 11.95 0 0 1-11.95 23.483Z")),
          moon_rays(parse_glyph("M2.128 23.907L1.507 21.47L0 23.484ZM3.932 25.113L4.291 22.623L2.128 23.907ZM5.138 26.917L6.422 24.754L3.932 25.113ZM5.561 29.045L7.575 27.538L5.138 26.917ZM5.138 31.173L7.575 30.552L5.561 29.045ZM3.932 32.977L6.422 33.336L5.138 31.173ZM0 23.484L-1.507 21.47L-2.128 23.907ZM-2.128 23.907L-4.291 22.623L-3.932 25.113ZM-3.932 25.113L-6.422 24.754L-5.138 26.917ZM-5.138 26.917L-7.575 27.538L-5.561 29.045ZM-5.561 29.045L-7.575 30.552L-5.138 31.173ZM-5.138 31.173L-6.422 33.336L-3.932 32.977Z")),
          system_half(parse_glyph("M0-11A11 11 0 0 1 0 11Z")) {}
};
inline const Glyphs& glyphs() { static const Glyphs value; return value; }

inline void draw_glyph(Gdiplus::Graphics& g, int kind, float cx, float cy, float size, Gdiplus::Color colour, float angle = 0.0f) {
    const auto& all = glyphs();
    Gdiplus::SolidBrush brush(colour);
    const auto state = g.Save();
    if ((kind == 0 || kind == 2) && angle != 0.0f) {
        Gdiplus::Matrix rotation;
        rotation.RotateAt(angle, Gdiplus::PointF(cx, cy));
        g.SetTransform(&rotation);
    }
    if (kind == 0) {
        const float scale = size / 26.0f;
        const float ox = cx - size / 2, oy = cy - size / 2;
        const float disc = 8.143f * scale;
        g.FillEllipse(&brush, cx - disc, cy - disc, disc * 2, disc * 2);
        Gdiplus::GraphicsPath rays;
        add_glyph_path(rays, all.sun_rays, scale, ox + 13 * scale, oy + 13 * scale);
        g.FillPath(&brush, &rays);
    } else if (kind == 1) {
        const float scale = size / 26.0f;
        const float ox = cx - size / 2, oy = cy - size / 2;
        Gdiplus::GraphicsPath half;
        add_glyph_path(half, all.system_half, scale, ox + 13 * scale, oy + 13 * scale);
        g.FillPath(&brush, &half);
        const float r = 9.6f * scale;
        Gdiplus::Pen ringPen(colour, std::max(1.0f, 2.8f * scale));
        g.DrawEllipse(&ringPen, cx - r, cy - r, r * 2, r * 2);
    } else {
        const float scale = size / 25.0f;
        const float ox = cx - size / 2 + 12.5f * scale;
        const float oy = cy - size / 2 - 15.95f * scale;
        Gdiplus::GraphicsPath crescent, rays;
        add_glyph_path(crescent, all.moon_crescent, scale, ox, oy);
        g.FillPath(&brush, &crescent);
        const float d = 5.561f * scale;
        g.FillEllipse(&brush, ox - d, oy + 29.045f * scale - d, d * 2, d * 2);
        add_glyph_path(rays, all.moon_rays, scale, ox, oy);
        g.FillPath(&brush, &rays);
    }
    g.Restore(state);
}

inline int option_index(Preference preference) {
    switch (preference) {
    case Preference::light: return 0;
    case Preference::system: return 1;
    default: return 2;
    }
}
inline Preference preference_for_index(int index) {
    switch (index) {
    case 0: return Preference::light;
    case 2: return Preference::dark;
    default: return Preference::system;
    }
}

constexpr UINT accessibleFocusMessage = WM_APP + 0x321;
constexpr UINT accessibleSelectMessage = WM_APP + 0x322;

class SegmentedControl : public SegmentedAccessibleHost {
public:
    std::function<void(Preference)> on_select;
    std::function<void()> on_escape;
    // Draws the parent's background/ambient into this control's DC so the
    // rounded track never shows a rectangular patch of flat colour.
    std::function<void(HDC, const RECT&)> on_paint_background;

    ~SegmentedControl() { destroy(); }
    bool create(HWND parent, int id) {
        static const ATOM atom = [] {
            WNDCLASSEXW type{}; type.cbSize = sizeof(type); type.style = CS_HREDRAW | CS_VREDRAW;
            type.lpfnWndProc = &SegmentedControl::window_proc; type.hInstance = GetModuleHandleW(nullptr);
            type.hCursor = LoadCursorW(nullptr, IDC_HAND); type.lpszClassName = L"NepTypeAppearanceSegmented";
            return RegisterClassExW(&type);
        }();
        if (!atom) return false;
        hwnd_ = CreateWindowExW(0, L"NepTypeAppearanceSegmented", L"Appearance", WS_CHILD | WS_VISIBLE | WS_TABSTOP,
                                0, 0, 0, 0, parent, reinterpret_cast<HMENU>(static_cast<INT_PTR>(id)), GetModuleHandleW(nullptr), this);
        if (!hwnd_) return false;
        accessible_ = new (std::nothrow) SegmentedAccessibleRoot(this);
        return true;
    }
    void destroy() {
        if (hwnd_) { KillTimer(hwnd_, 1); DestroyWindow(hwnd_); hwnd_ = nullptr; }
        if (accessible_) { accessible_->detach(); accessible_->Release(); accessible_ = nullptr; }
    }
    HWND hwnd() const { return hwnd_; }
    void place(int x, int y, int width, int height, int dpi) {
        if (!hwnd_) return;
        dpi_ = dpi; accessibleDpi_.store(dpi, std::memory_order_relaxed);
        MoveWindow(hwnd_, x, y, width, height, TRUE);
    }
    void set_dpi(int dpi) { dpi_ = dpi; accessibleDpi_.store(dpi, std::memory_order_relaxed); if (hwnd_) InvalidateRect(hwnd_, nullptr, FALSE); }
    void set_state(Preference pref, bool dark, bool system_dark, bool high_contrast, const Palette& p, bool animate) {
        palette_ = p;
        if (!started_) {
            preference_ = pref; dark_ = dark; system_dark_ = system_dark; high_contrast_ = high_contrast;
            accessibleIndex_.store(option_index(pref), std::memory_order_release);
            accessibleDark_.store(dark, std::memory_order_relaxed);
            accessibleSystemDark_.store(system_dark, std::memory_order_relaxed);
            from_pick_ = to_pick_ = static_cast<double>(option_index(pref));
            progress_ = 1; started_ = true;
            if (hwnd_) InvalidateRect(hwnd_, nullptr, FALSE);
            return;
        }
        const bool preference_changed = pref != preference_;
        const bool changed = preference_changed || dark != dark_ || system_dark != system_dark_ || high_contrast != high_contrast_;
        if (!changed) { if (hwnd_) InvalidateRect(hwnd_, nullptr, FALSE); return; }
        const int old_index = option_index(preference_);
        const int new_index = option_index(pref);
        const double current_pick = progress_ >= 1 ? to_pick_ : from_pick_ + (to_pick_ - from_pick_) * flag_ease(progress_);
        from_pick_ = current_pick; to_pick_ = static_cast<double>(new_index); progress_ = 0;
        preference_ = pref; dark_ = dark; system_dark_ = system_dark; high_contrast_ = high_contrast;
        accessibleIndex_.store(new_index, std::memory_order_release);
        accessibleDark_.store(dark, std::memory_order_relaxed);
        accessibleSystemDark_.store(system_dark, std::memory_order_relaxed);
        KillTimer(hwnd_, 1);
        if (animate && new_index != old_index && animations_enabled() && hwnd_ && IsWindowVisible(hwnd_)) {
            started_at_ = GetTickCount64();
            SetTimer(hwnd_, 1, 15, nullptr);
        } else {
            progress_ = 1;
        }
        if (preference_changed && accessible_) accessible_->announce_selection();
        if (hwnd_) InvalidateRect(hwnd_, nullptr, FALSE);
    }
    Preference preference() const { return preference_; }
    bool dark() const { return dark_; }
    bool focused() const { return hwnd_ && GetFocus() == hwnd_; }
    // Test helpers: reveal the eased selection progress and real activation count.
    double progress() const { return progress_; }
    unsigned activation_count() const { return activations_; }
    void snap_animation() { KillTimer(hwnd_, 1); progress_ = 1; if (hwnd_) InvalidateRect(hwnd_, nullptr, FALSE); }

    // SegmentedAccessibleHost
    HWND accessible_window() const override { return hwnd_; }
    Preference accessible_preference() const override { return preference_for_index(accessibleIndex_.load(std::memory_order_acquire)); }
    bool accessible_dark() const override { return accessibleDark_.load(std::memory_order_relaxed); }
    bool accessible_system_dark() const override { return accessibleSystemDark_.load(std::memory_order_relaxed); }
    bool accessible_focused() const override { return accessibleFocused_.load(std::memory_order_acquire); }
    RECT accessible_window_rect() const override {
        RECT rect{}; if (hwnd_) GetWindowRect(hwnd_, &rect); return rect;
    }
    RECT accessible_option_rect(int index) const override {
        RECT out{}; if (!hwnd_) return out;
        RECT client{}; GetClientRect(hwnd_, &client);
        const int dpi = accessibleDpi_.load(std::memory_order_relaxed);
        const int em = MulDiv(32, dpi, 96), track = 3 * em;
        const int left = (client.right - track) / 2, top = (client.bottom - em) / 2;
        const int x = left + std::clamp(index, 0, 2) * (track / 3);
        POINT points[2] = {{x, top}, {x + track / 3, top + em}};
        MapWindowPoints(hwnd_, nullptr, points, 2);
        out = {points[0].x, points[0].y, points[1].x, points[1].y};
        return out;
    }
    void accessible_focus() override { if (hwnd_) PostMessageW(hwnd_, accessibleFocusMessage, 0, 0); }
    void accessible_select(int index) override { if (hwnd_) PostMessageW(hwnd_, accessibleSelectMessage, static_cast<WPARAM>(index), 0); }

private:
    HWND hwnd_ = nullptr;
    SegmentedAccessibleRoot* accessible_ = nullptr;
    bool provider_served_ = false; // UI Automation asked for the provider, so it must be disconnected
    std::atomic<int> accessibleIndex_{1};
    std::atomic<int> accessibleDpi_{96};
    std::atomic<bool> accessibleDark_{false}, accessibleSystemDark_{false}, accessibleFocused_{false};
    Preference preference_ = Preference::system;
    bool dark_ = false, system_dark_ = false, high_contrast_ = false, started_ = false;
    Palette palette_{};
    double from_pick_ = 1, to_pick_ = 1, progress_ = 1;
    ULONGLONG started_at_ = 0;
    int dpi_ = 96;
    unsigned activations_ = 0;

    static LRESULT CALLBACK window_proc(HWND window, UINT message, WPARAM wParam, LPARAM lParam) {
        if (message == WM_NCCREATE) {
            auto* self = static_cast<SegmentedControl*>(reinterpret_cast<CREATESTRUCTW*>(lParam)->lpCreateParams);
            self->hwnd_ = window;
            SetWindowLongPtrW(window, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(self));
            return TRUE;
        }
        auto* self = reinterpret_cast<SegmentedControl*>(GetWindowLongPtrW(window, GWLP_USERDATA));
        if (!self) return DefWindowProcW(window, message, wParam, lParam);
        if (message == WM_GETOBJECT && static_cast<LONG>(lParam) == UiaRootObjectId && self->accessible_) {
            self->provider_served_ = true;
            return uia_return_provider(window, wParam, lParam, self->accessible_);
        }
        if (message == WM_DESTROY && self->provider_served_ && self->accessible_) {
            self->provider_served_ = false;
            uia_disconnect(window, self->accessible_);
        }
        const LRESULT result = self->handle(message, wParam, lParam);
        if (message == WM_NCDESTROY) {
            self->accessibleFocused_.store(false, std::memory_order_release);
            if (self->accessible_) self->accessible_->detach();
            self->hwnd_ = nullptr; SetWindowLongPtrW(window, GWLP_USERDATA, 0);
        }
        return result;
    }
    int index_at(LPARAM lParam) const {
        RECT client{}; GetClientRect(hwnd_, &client);
        const int em = MulDiv(32, dpi_, 96), track = 3 * em;
        const int left = (client.right - track) / 2;
        const int x = static_cast<short>(LOWORD(lParam)) - left;
        if (x < 0 || x >= track) return -1;
        return std::clamp(x / std::max(1, em), 0, 2);
    }
    void choose(int index) {
        if (index < 0 || index > 2) return;
        const auto next = preference_for_index(index);
        if (next != preference_ && on_select) on_select(next);
    }
    LRESULT handle(UINT message, WPARAM wParam, LPARAM lParam) {
        switch (message) {
        case accessibleFocusMessage:
            SetFocus(hwnd_); return 0;
        case accessibleSelectMessage:
            choose(static_cast<int>(wParam)); return 0;
        case WM_ERASEBKGND: return 1;
        case WM_PAINT: { PAINTSTRUCT paint{}; HDC dc = BeginPaint(hwnd_, &paint); draw(dc); EndPaint(hwnd_, &paint); return 0; }
        case WM_LBUTTONDOWN: SetFocus(hwnd_); choose(index_at(lParam)); return 0;
        case WM_SETFOCUS: case WM_KILLFOCUS: {
            const bool gained = message == WM_SETFOCUS;
            accessibleFocused_.store(gained, std::memory_order_release);
            InvalidateRect(hwnd_, nullptr, FALSE);
            if (accessible_ && gained) accessible_->announce_focus();
            return 0;
        }
        case WM_GETDLGCODE: {
            if (lParam) {
                const auto* event = reinterpret_cast<const MSG*>(lParam);
                if (event->message == WM_KEYDOWN && (event->wParam == VK_ESCAPE || event->wParam == VK_RETURN || event->wParam == VK_SPACE))
                    return DLGC_WANTMESSAGE;
            }
            return DLGC_WANTARROWS | DLGC_WANTCHARS;
        }
        case WM_KEYDOWN: {
            const int current = option_index(preference_);
            switch (wParam) {
            case VK_LEFT: case VK_UP: choose(std::max(0, current - 1)); return 0;
            case VK_RIGHT: case VK_DOWN: choose(std::min(2, current + 1)); return 0;
            case VK_HOME: choose(0); return 0;
            case VK_END: choose(2); return 0;
            case VK_SPACE: case VK_RETURN:
                ++activations_;
                choose(current);
                if (accessible_) accessible_->announce_selection();
                return 0;
            case VK_ESCAPE: if (on_escape) on_escape(); return 0;
            default: break;
            }
            return 0;
        }
        case WM_CHAR: return 0;
        case WM_TIMER: {
            const double elapsed = static_cast<double>(GetTickCount64() - started_at_) / 450.0;
            progress_ = animations_enabled() ? std::min(1.0, elapsed) : 1.0;
            if (progress_ >= 1) KillTimer(hwnd_, 1);
            InvalidateRect(hwnd_, nullptr, FALSE);
            return 0;
        }
        case WM_NCDESTROY: KillTimer(hwnd_, 1); return 0;
        default: return DefWindowProcW(hwnd_, message, wParam, lParam);
        }
    }
    void draw(HDC dc) {
        RECT client{}; GetClientRect(hwnd_, &client);
        ensure_gdiplus();
        Gdiplus::Graphics g(dc);
        g.SetSmoothingMode(Gdiplus::SmoothingModeAntiAlias);
        g.SetPixelOffsetMode(Gdiplus::PixelOffsetModeHalf);
        if (on_paint_background) {
            on_paint_background(dc, client);
        } else {
            Gdiplus::SolidBrush back(gd(palette_.background));
            g.FillRectangle(&back, 0, 0, client.right, client.bottom);
        }
        const float em = static_cast<float>(MulDiv(32, dpi_, 96));
        const float trackW = 3 * em, trackH = em;
        const float left = (static_cast<float>(client.right) - trackW) / 2;
        const float top = (static_cast<float>(client.bottom) - trackH) / 2;
        const float border = std::max(1.0f, 0.0417f * em);
        const double t = std::clamp(progress_, 0.0, 1.0);
        const double eased = t >= 1 ? 1 : flag_ease(t);
        const double pick = from_pick_ + (to_pick_ - from_pick_) * eased;
        const bool hc = palette_.high_contrast;
        const Colour ink = palette_.ink;
        const Colour base = palette_.background;
        // Resolve the control from the new palette immediately so it stays crisp
        // when lifted above the window cross-fade. Opaque pre-blended surfaces
        // avoid GDI+ alpha blending on window DCs and keep high contrast crisp.
        const Colour trackFill = hc ? base : blend(base, ink, 0.08);
        const Colour outlineColour = hc ? ink : blend(base, ink, 0.22);
        const Colour shadowColour = hc ? trackFill : blend(trackFill, color(0, 0, 0), 0.22);
        Gdiplus::GraphicsPath trackPath;
        rounded(trackPath, left, top, trackW, trackH, trackH / 2);
        Gdiplus::SolidBrush trackBrush(gd(trackFill));
        g.FillPath(&trackBrush, &trackPath);
        Gdiplus::Pen outline(gd(outlineColour), border);
        g.DrawPath(&outline, &trackPath);
        const float pillD = 0.8333f * em;
        const float pillLeft = left + border + 0.125f * em + static_cast<float>(pick) * 0.9167f * em;
        const float pillTop = top + (trackH - pillD) / 2;
        Gdiplus::SolidBrush shadow(gd(shadowColour));
        g.FillEllipse(&shadow, pillLeft, pillTop + 1, pillD, pillD);
        Gdiplus::SolidBrush pillBrush(gd(palette_.crimson));
        g.FillEllipse(&pillBrush, pillLeft, pillTop, pillD, pillD);
        const float pad = 0.0833f * em;
        const float contentLeft = left + border + pad;
        const float cellW = (trackW - 2 * (border + pad)) / 3;
        const float cy = top + trackH / 2;
        const float glyph = 0.48f * em;
        const int toIndex = static_cast<int>(std::lround(to_pick_)), fromIndex = static_cast<int>(std::lround(from_pick_));
        const Colour unselected = hc ? ink : blend(trackFill, ink, 0.62);
        const float pillCenter = pillLeft + pillD / 2;
        for (int index = 0; index < 3; ++index) {
            const float x = contentLeft + cellW * (static_cast<float>(index) + 0.5f);
            // Only the glyph under the moving pill takes the emblem colour, so
            // unselected glyphs keep their track contrast during a theme switch.
            const double selected = std::clamp(1.0 - static_cast<double>(std::fabs(pillCenter - x)) / (cellW * 0.45), 0.0, 1.0);
            const Colour glyphColor = blend(unselected, palette_.emblem, selected);
            float angle = 0.0f;
            if (t < 1 && toIndex != fromIndex && (index == 0 || index == 2) && (index == toIndex || index == fromIndex)) {
                const double spin = std::sin(3.14159265358979323846 * t) * 28.0;
                angle = static_cast<float>(index == toIndex ? spin : -spin);
            }
            draw_glyph(g, index, x, cy, glyph, gd(glyphColor), angle);
        }
        if (focused()) {
            const int selected = option_index(preference_);
            const float x = contentLeft + cellW * (static_cast<float>(selected) + 0.5f);
            const float radius = 0.46f * em;
            Gdiplus::Pen focus(gd(palette_.ring), std::max(2.0f, 2.0f * static_cast<float>(dpi_) / 96.0f));
            g.DrawEllipse(&focus, x - radius, cy - radius, radius * 2, radius * 2);
        }
    }
};
} // namespace neptype::appearance::ui
