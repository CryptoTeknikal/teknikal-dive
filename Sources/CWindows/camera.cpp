#include <windows.h>

#include <algorithm>
#include <string>
#include <objidl.h>
#include <shlwapi.h>
#include <wrl/client.h>

namespace Gdiplus {
using std::max;
using std::min;
}
#include <gdiplus.h>

#include "cwindows.h"

#pragma comment(lib, "gdi32.lib")
#pragma comment(lib, "gdiplus.lib")
#pragma comment(lib, "shlwapi.lib")

using Microsoft::WRL::ComPtr;

static void start_drawing() {
    static const bool is_started = [] {
        Gdiplus::GdiplusStartupInput input;
        ULONG_PTR token;
        return Gdiplus::GdiplusStartup(&token, &input, nullptr) == Gdiplus::Ok;
    }();
    (void)is_started;
}

static HBITMAP shoot(const RECT &area, int width, int height) {
    HDC screen = GetDC(nullptr), memory = CreateCompatibleDC(screen);
    HBITMAP bitmap = CreateCompatibleBitmap(screen, width, height);
    HGDIOBJ before = SelectObject(memory, bitmap);
    SetStretchBltMode(memory, HALFTONE);
    StretchBlt(
        memory, 0, 0, width, height, screen, area.left, area.top, area.right - area.left, area.bottom - area.top,
        SRCCOPY | CAPTUREBLT);
    SelectObject(memory, before);
    DeleteDC(memory);
    ReleaseDC(nullptr, screen);
    return bitmap;
}

bool screen_picture(int32_t x, int32_t y, int32_t widest, void *context, OnPicture on_picture) {
    start_drawing();
    MONITORINFO monitor = {sizeof monitor};
    if (!GetMonitorInfoW(MonitorFromPoint({x, y}, MONITOR_DEFAULTTONEAREST), &monitor)) return false;
    RECT area = monitor.rcMonitor;
    int full = area.right - area.left, width = std::min((int)widest, full);
    int height = MulDiv(area.bottom - area.top, width, full);
    HBITMAP bitmap = shoot(area, width, height);
    CLSID format;
    CLSIDFromString(L"{557CF401-1A04-11D3-9A73-0000F81EF32E}", &format);
    ULONG quality = 60;
    Gdiplus::EncoderParameters options = {
        1, {{Gdiplus::EncoderQuality, 1, Gdiplus::EncoderParameterValueTypeLong, &quality}}};
    ComPtr<IStream> stream;
    stream.Attach(SHCreateMemStream(nullptr, 0));
    bool is_saved = Gdiplus::Bitmap(bitmap, nullptr).Save(stream.Get(), &format, &options) == Gdiplus::Ok;
    DeleteObject(bitmap);
    if (!is_saved) return false;
    STATSTG state = {};
    stream->Stat(&state, STATFLAG_NONAME);
    std::string jpeg((size_t)state.cbSize.QuadPart, 0);
    stream->Seek({}, STREAM_SEEK_SET, nullptr);
    ULONG read = 0;
    stream->Read(jpeg.data(), (ULONG)jpeg.size(), &read);
    on_picture(context, jpeg.data(), (int32_t)read, width, height, {area.left, area.top, area.right, area.bottom});
    return true;
}
