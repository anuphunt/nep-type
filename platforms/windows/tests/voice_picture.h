#pragma once
// A part of the screen as a PNG file.
#include "../include/voice_draw.h"
#include <filesystem>
#include <stdexcept>

namespace neptype::test {
inline void save_screen(const std::filesystem::path& file, const RECT& area) {
    const HDC from = GetDC(nullptr), to = CreateCompatibleDC(from); const int width = area.right - area.left, height = area.bottom - area.top;
    const HBITMAP bitmap = CreateCompatibleBitmap(from, width, height); const auto old = SelectObject(to, bitmap);
    BitBlt(to, 0, 0, width, height, from, area.left, area.top, SRCCOPY | CAPTUREBLT); SelectObject(to, old);
    bool saved = false;
    {
        voice::draw::Canvas starts(to); // GDI+ is ready
        Gdiplus::Bitmap image(bitmap, nullptr); CLSID png{};
        saved = SUCCEEDED(CLSIDFromString(L"{557CF406-1A04-11D3-9A73-0000F81EF32E}", &png)) && image.Save(file.c_str(), &png, nullptr) == Gdiplus::Ok;
    }
    DeleteObject(bitmap); DeleteDC(to); ReleaseDC(nullptr, from);
    if (!saved) throw std::runtime_error("A picture could not be saved");
}
}
