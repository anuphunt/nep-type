#pragma once
// Shared GDI+ helpers and the low-opacity dawn/dusk atmosphere used by the
// Windows typing pad and voice practice window. Clipped to the target DC;
// never painted over content surfaces.
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include "appearance.h"
#include <windows.h>
#include <gdiplus.h>
#include <algorithm>
#include <cmath>

namespace neptype::appearance::ui {

inline void ensure_gdiplus() {
    static const ULONG_PTR token = [] {
        Gdiplus::GdiplusStartupInput input;
        ULONG_PTR value = 0;
        Gdiplus::GdiplusStartup(&value, &input, nullptr);
        return value;
    }();
    (void)token;
}
inline Gdiplus::Color gd(Colour c, unsigned opacity = 255) {
    return Gdiplus::Color(static_cast<BYTE>(opacity), static_cast<BYTE>(red(c)),
                          static_cast<BYTE>(green(c)), static_cast<BYTE>(blue(c)));
}

inline void paint_ambient(HDC dc, const Palette& palette, int widthPx, int heightPx,
                          POINT origin = {0, 0}, const RECT* clip = nullptr) {
    ensure_gdiplus();
    Gdiplus::Graphics graphics(dc);
    if (clip) graphics.SetClip(Gdiplus::Rect(clip->left, clip->top, clip->right - clip->left, clip->bottom - clip->top));
    if (origin.x || origin.y) graphics.TranslateTransform(static_cast<float>(-origin.x), static_cast<float>(-origin.y));
    graphics.SetSmoothingMode(Gdiplus::SmoothingModeAntiAlias);
    const float width = static_cast<float>(widthPx), height = static_cast<float>(heightPx);
    if (palette.high_contrast) {
        Gdiplus::SolidBrush solid(gd(palette.background));
        graphics.FillRectangle(&solid, 0.0f, 0.0f, width, height);
        return;
    }
    Gdiplus::SolidBrush background(gd(palette.background));
    graphics.FillRectangle(&background, 0.0f, 0.0f, width, height);
    if (width <= 0 || height <= 0) return;
    const auto argb = [](unsigned r, unsigned g, unsigned b, unsigned alpha) {
        return Gdiplus::Color(static_cast<BYTE>(alpha), static_cast<BYTE>(r), static_cast<BYTE>(g), static_cast<BYTE>(b));
    };
    // The base carries the same faint top-to-bottom tint as the Mac/phone screens.
    if (palette.is_dark) {
        Gdiplus::LinearGradientBrush top(Gdiplus::PointF(0, 0), Gdiplus::PointF(0, height * 0.55f),
                                         argb(150, 185, 255, 22), argb(150, 185, 255, 0));
        graphics.FillRectangle(&top, 0.0f, 0.0f, width, height * 0.55f);
    } else {
        Gdiplus::LinearGradientBrush top(Gdiplus::PointF(0, 0), Gdiplus::PointF(0, height * 0.42f),
                                         argb(255, 252, 244, 34), argb(255, 252, 244, 0));
        graphics.FillRectangle(&top, 0.0f, 0.0f, width, height * 0.42f);
        Gdiplus::LinearGradientBrush bottom(Gdiplus::PointF(0, height * 0.42f), Gdiplus::PointF(0, height),
                                            argb(255, 224, 180, 0), argb(255, 224, 180, 10));
        graphics.FillRectangle(&bottom, 0.0f, height * 0.42f, width, height * 0.58f);
    }
    const float ox = width * 0.80f, oy = -height * 0.08f;
    const float radius = std::max(width, height) * 0.72f * 0.78f;
    Gdiplus::GraphicsPath ellipse;
    ellipse.AddEllipse(ox - radius, oy - radius, radius * 2, radius * 2);
    Gdiplus::PathGradientBrush glow(&ellipse);
    glow.SetCenterPoint(Gdiplus::PointF(ox, oy));
    glow.SetCenterColor(palette.is_dark ? argb(190, 210, 255, 33) : argb(255, 196, 92, 66));
    Gdiplus::Color surround = palette.is_dark ? argb(190, 210, 255, 0) : argb(255, 196, 92, 0);
    int count = 1;
    glow.SetSurroundColors(&surround, &count);
    graphics.FillPath(&glow, &ellipse);
    if (!palette.is_dark) {
        // Rays are clipped to an oval and melted into the background toward its rim,
        // leaving a subtle dawn fan near the top-right corner.
        const float rx = width * 0.72f, ry = height * 0.62f;
        Gdiplus::GraphicsPath clipPath; clipPath.AddEllipse(ox - rx, oy - ry, rx * 2, ry * 2);
        const auto state = graphics.Save();
        graphics.SetClip(&clipPath);
        Gdiplus::SolidBrush ray(argb(255, 184, 76, 18));
        const float reach = std::max(width, height) * 2.0f;
        for (int i = 0; i < 30; ++i) {
            const float angle = (static_cast<float>(i) * 12.0f - 1.2f) * 3.14159265f / 180.0f;
            const float next = (static_cast<float>(i) * 12.0f + 1.2f) * 3.14159265f / 180.0f;
            Gdiplus::PointF points[] = {{ox, oy},
                {ox + std::cos(angle) * reach, oy + std::sin(angle) * reach},
                {ox + std::cos(next) * reach, oy + std::sin(next) * reach}};
            graphics.FillPolygon(&ray, points, 3);
        }
        graphics.Restore(state);
        Gdiplus::PathGradientBrush fade(&clipPath);
        fade.SetCenterPoint(Gdiplus::PointF(ox, oy));
        fade.SetCenterColor(gd(palette.background, 0));
        Gdiplus::Color fadeEdge = gd(palette.background);
        int fadeCount = 1;
        fade.SetSurroundColors(&fadeEdge, &fadeCount);
        graphics.FillPath(&fade, &clipPath);
    } else {
        static const float stars[][3] = {{24, 40, 0.55f}, {130, 92, 0.40f}, {210, 18, 0.48f}, {76, 170, 0.38f}, {250, 140, 0.62f}, {180, 230, 0.38f}};
        const float field = height * 0.56f;
        for (int row = -1; row * 260.0f < field + 260.0f; ++row)
            for (float xBase = 0; xBase < width; xBase += 280.0f)
                for (const auto& star : stars) {
                    const float x = xBase + star[0], y = static_cast<float>(row + 1) * 260.0f + star[1];
                    if (x > width || y > field) continue;
                    const float mask = std::clamp((field - y) / (field * 0.72f), 0.0f, 1.0f);
                    const BYTE alpha = static_cast<BYTE>(std::lround(92.0f * mask * mask));
                    if (!alpha) continue;
                    Gdiplus::SolidBrush dot(argb(255, 255, 255, alpha));
                    graphics.FillEllipse(&dot, x - star[2], y - star[2], star[2] * 2, star[2] * 2);
                }
    }
}

// One cached atmosphere bitmap per window (rebuilt on size or palette change),
// so animations and timer repaints only BitBlt the static background.
class AmbientCache {
    HDC dc_ = nullptr;
    HBITMAP bitmap_ = nullptr;
    HGDIOBJ previous_ = nullptr;
    int width_ = 0, height_ = 0;
    Palette palette_{};
    bool valid_ = false;
public:
    AmbientCache() = default;
    ~AmbientCache() { reset(); }
    AmbientCache(const AmbientCache&) = delete;
    AmbientCache& operator=(const AmbientCache&) = delete;
    void reset() {
        if (dc_ && previous_) SelectObject(dc_, previous_);
        if (dc_) DeleteDC(dc_);
        if (bitmap_) DeleteObject(bitmap_);
        dc_ = nullptr; bitmap_ = nullptr; previous_ = nullptr;
        width_ = height_ = 0; valid_ = false;
    }
    void ensure(HDC reference, const Palette& palette, int width, int height) {
        if (valid_ && width_ == width && height_ == height && palette_ == palette) return;
        reset();
        if (!reference || width <= 0 || height <= 0) return;
        BITMAPINFO info{}; info.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
        info.bmiHeader.biWidth = width; info.bmiHeader.biHeight = -height;
        info.bmiHeader.biPlanes = 1; info.bmiHeader.biBitCount = 32; info.bmiHeader.biCompression = BI_RGB;
        void* bits = nullptr;
        dc_ = CreateCompatibleDC(reference);
        bitmap_ = CreateDIBSection(reference, &info, DIB_RGB_COLORS, &bits, nullptr, 0);
        if (!dc_ || !bitmap_) { reset(); return; }
        previous_ = SelectObject(dc_, bitmap_);
        paint_ambient(dc_, palette, width, height);
        GdiFlush();
        width_ = width; height_ = height; palette_ = palette; valid_ = true;
    }
    void draw(HDC target, const Palette& palette, int width, int height,
              POINT origin = {0, 0}, const RECT* clip = nullptr) {
        ensure(target, palette, width, height);
        if (!valid_) { paint_ambient(target, palette, width, height, origin, clip); return; }
        if (clip) {
            const int saved = SaveDC(target);
            IntersectClipRect(target, clip->left, clip->top, clip->right, clip->bottom);
            BitBlt(target, clip->left, clip->top, clip->right - clip->left, clip->bottom - clip->top,
                   dc_, clip->left + origin.x, clip->top + origin.y, SRCCOPY);
            RestoreDC(target, saved);
        } else {
            BitBlt(target, 0, 0, width, height, dc_, origin.x, origin.y, SRCCOPY);
        }
    }
};

} // namespace neptype::appearance::ui
