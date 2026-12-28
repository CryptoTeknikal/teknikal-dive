#include <windows.h>

#include <objidl.h>

#include <algorithm>

namespace Gdiplus {
using std::max;
using std::min;
}
#include <gdiplus.h>

#include <cmath>
#include <functional>
#include <memory>
#include <string>
#include <thread>

#include "text.h"
#include "ui.h"

#pragma comment(lib, "gdi32.lib")
#pragma comment(lib, "gdiplus.lib")
#pragma comment(lib, "user32.lib")

using namespace Gdiplus;

static const UINT run_message = WM_APP + 1;
static const Color blue(255, 0x29, 0x62, 0xFF);

struct Overlay {
    HWND window = nullptr;
    double alpha = 0, wanted_alpha = 0, fade_step = 0;
};

static Overlay arrow, ring;
static std::wstring label;
static double text_scale = 1, screen_scale = 1;
static POINT tip, from, to;
static ULONGLONG glide_began, pressed_at;
static double glide_time;
static bool is_label_left, is_label_above;
static RECT marked;

static GraphicsPath *capsule(const RectF &area, float radius) {
    GraphicsPath *path = new GraphicsPath;
    float size = radius * 2;
    path->AddArc(area.X, area.Y, size, size, 180, 90);
    path->AddArc(area.GetRight() - size, area.Y, size, size, 270, 90);
    path->AddArc(area.GetRight() - size, area.GetBottom() - size, size, size, 0, 90);
    path->AddArc(area.X, area.GetBottom() - size, size, size, 90, 90);
    path->CloseFigure();
    return path;
}

static void show(Overlay &overlay, POINT corner, SIZE size, const std::function<void(Graphics &)> &draw) {
    BITMAPINFO info = {};
    info.bmiHeader = {sizeof info.bmiHeader, size.cx, -size.cy, 1, 32, BI_RGB};
    void *bits = nullptr;
    HDC memory = CreateCompatibleDC(nullptr);
    HBITMAP bitmap = CreateDIBSection(memory, &info, DIB_RGB_COLORS, &bits, nullptr, 0);
    HGDIOBJ before = SelectObject(memory, bitmap);
    {
        Bitmap canvas(size.cx, size.cy, size.cx * 4, PixelFormat32bppPARGB, (BYTE *)bits);
        Graphics graphics(&canvas);
        graphics.SetSmoothingMode(SmoothingModeAntiAlias);
        graphics.SetTextRenderingHint(TextRenderingHintAntiAlias);
        draw(graphics);
    }
    POINT origin = {};
    BLENDFUNCTION blend = {AC_SRC_OVER, 0, (BYTE)std::lround(overlay.alpha * 255), AC_SRC_ALPHA};
    UpdateLayeredWindow(overlay.window, nullptr, &corner, &size, memory, &origin, 0, &blend, ULW_ALPHA);
    SelectObject(memory, before);
    DeleteObject(bitmap);
    DeleteDC(memory);
}

static void draw_halo(Graphics &graphics, PointF at, float scale) {
    float radius = 34 * scale;
    GraphicsPath path;
    path.AddEllipse(at.X - radius, at.Y - radius, radius * 2, radius * 2);
    PathGradientBrush brush(&path);
    Color edge(0, 0x29, 0x62, 0xFF);
    int count = 1;
    brush.SetCenterColor(Color(115, 0x29, 0x62, 0xFF));
    brush.SetSurroundColors(&edge, &count);
    graphics.FillPath(&brush, &path);
}

static void draw_ripple(Graphics &graphics, PointF at, float scale) {
    double part = (double)(GetTickCount64() - pressed_at) / 400;
    if (!pressed_at || part >= 1) return;
    float radius = (float)(30 * scale * (0.25 + 0.75 * (1 - std::pow(1 - part, 2))));
    Pen pen(Color((BYTE)(255 * (1 - part)), 0x29, 0x62, 0xFF), 3 * scale);
    graphics.DrawEllipse(&pen, at.X - radius, at.Y - radius, radius * 2, radius * 2);
}

static void draw_arrow(Graphics &graphics, PointF at, float scale) {
    float width = 23 * scale, height = 25 * scale;
    PointF corners[] = {
        at, {at.X + width * 0.3f, at.Y + height}, {at.X + width * 0.5f, at.Y + height * 0.6f},
        {at.X + width, at.Y + height * 0.44f}};
    SolidBrush fill(blue);
    Pen edge(Color(255, 255, 255, 255), 2 * scale);
    edge.SetLineJoin(LineJoinRound);
    graphics.FillPolygon(&fill, corners, 4);
    graphics.DrawPolygon(&edge, corners, 4);
}

static void draw_label(Graphics &graphics, PointF at, float scale) {
    if (label.empty()) return;
    float size = (float)(scale * text_scale), widest = 250 * size;
    FontFamily family(L"Segoe UI Semibold");
    Font font(&family, 12 * size, FontStyleRegular, UnitPixel);
    StringFormat format;
    format.SetTrimming(StringTrimmingEllipsisCharacter);
    format.SetFormatFlags(StringFormatFlagsNoWrap);
    format.SetAlignment(StringAlignmentCenter);
    format.SetLineAlignment(StringAlignmentCenter);
    RectF wanted;
    graphics.MeasureString(label.c_str(), (int)label.size(), &font, PointF(0, 0), &wanted);
    float width = std::min(std::ceil(wanted.Width) + 16 * size, widest), height = std::ceil(26 * size);
    float left = is_label_left ? at.X - 8 * scale - width : at.X + 18 * scale;
    float top = is_label_above ? at.Y - 8 * scale - height : at.Y + 24 * scale;
    RectF area(left, top, width, height);
    std::unique_ptr<GraphicsPath> shape(capsule(area, height / 2));
    SolidBrush fill(blue), white(Color(255, 255, 255, 255));
    Pen edge(Color(90, 255, 255, 255), 1);
    graphics.FillPath(&fill, shape.get());
    graphics.DrawPath(&edge, shape.get());
    graphics.DrawString(label.c_str(), (int)label.size(), &font, area, &format, &white);
}

static void draw_all() {
    float scale = (float)screen_scale, across = (float)(24 + 250 * text_scale) * scale, down = (float)(30 + 34 * text_scale) * scale;
    SIZE size = {(LONG)across * 2, (LONG)down * 2};
    PointF at((float)(size.cx / 2), (float)(size.cy / 2));
    show(arrow, {tip.x - size.cx / 2, tip.y - size.cy / 2}, size, [&](Graphics &graphics) {
        draw_halo(graphics, {at.X + 7 * scale, at.Y + 8 * scale}, scale);
        draw_ripple(graphics, at, scale);
        draw_arrow(graphics, at, scale);
        draw_label(graphics, at, scale);
    });
}

static void draw_ring() {
    int margin = (int)std::lround(5 * screen_scale);
    SIZE size = {marked.right - marked.left + margin * 2, marked.bottom - marked.top + margin * 2};
    if (size.cx <= margin * 2 || size.cy <= margin * 2) return;
    show(ring, {marked.left - margin, marked.top - margin}, size, [&](Graphics &graphics) {
        float inset = (float)(2 * screen_scale);
        RectF area(inset, inset, (float)size.cx - inset * 2, (float)size.cy - inset * 2);
        float radius = std::min((float)(7 * screen_scale), std::min(area.Width, area.Height) / 2);
        std::unique_ptr<GraphicsPath> shape(capsule(area, radius));
        Pen pen(blue, (float)(3 * screen_scale));
        graphics.DrawPath(&pen, shape.get());
    });
}

static bool step_fade(Overlay &overlay) {
    if (overlay.alpha == overlay.wanted_alpha) return false;
    double left = overlay.wanted_alpha - overlay.alpha;
    overlay.alpha += std::clamp(left, -overlay.fade_step, overlay.fade_step);
    if (overlay.alpha == 0) ShowWindow(overlay.window, SW_HIDE);
    return true;
}

static void fade(Overlay &overlay, double alpha, double seconds) {
    if (alpha > 0)
        SetWindowPos(overlay.window, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_SHOWWINDOW);
    overlay.wanted_alpha = alpha;
    overlay.fade_step = 0.01 / seconds;
}

static void turn_label() {
    MONITORINFO monitor = {sizeof monitor};
    HMONITOR under = MonitorFromPoint(to, MONITOR_DEFAULTTONEAREST);
    GetMonitorInfoW(under, &monitor);
    is_label_left = to.x + (18 + 250 * text_scale) * screen_scale > monitor.rcMonitor.right;
    is_label_above = to.y + (24 + 30 * text_scale) * screen_scale > monitor.rcMonitor.bottom;
}

static void step(HWND window) {
    bool is_moving = false;
    if (glide_time > 0) {
        double part = std::min(1.0, (double)(GetTickCount64() - glide_began) / (glide_time * 1000));
        double eased = part * part * (3 - 2 * part);
        tip = {from.x + (LONG)std::lround((to.x - from.x) * eased), from.y + (LONG)std::lround((to.y - from.y) * eased)};
        if (part >= 1) glide_time = 0;
        is_moving = true;
    }
    if (pressed_at && GetTickCount64() - pressed_at > 450) pressed_at = 0;
    bool is_fading = step_fade(arrow), is_ring_fading = step_fade(ring);
    if (is_moving || is_fading || pressed_at) draw_all();
    if (is_ring_fading) draw_ring();
    if (!is_moving && !is_fading && !is_ring_fading && !pressed_at) KillTimer(window, 1);
}

static LRESULT CALLBACK handle(HWND window, UINT message, WPARAM word, LPARAM extra) {
    if (message == run_message) (*(const std::function<void()> *)extra)();
    if (message == WM_TIMER) step(window);
    if (message == WM_NCHITTEST) return HTTRANSPARENT;
    return DefWindowProcW(window, message, word, extra);
}

static HWND make_overlay(const wchar_t *title) {
    DWORD style = WS_EX_LAYERED | WS_EX_TRANSPARENT | WS_EX_TOPMOST | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE;
    return CreateWindowExW(
        style, L"TeknikalDivePointer", title, WS_POPUP, 0, 0, 1, 1, nullptr, nullptr, GetModuleHandleW(nullptr), nullptr);
}

static void run(const std::function<void()> &work) {
    if (!arrow.window) return;
    SendMessageW(arrow.window, run_message, 0, (LPARAM)&work);
}

static void move_on() { SetTimer(arrow.window, 1, 10, nullptr); }

void pointer_start(void) {
    HANDLE ready = CreateEventW(nullptr, TRUE, FALSE, nullptr);
    std::thread([ready] {
        GdiplusStartupInput input;
        ULONG_PTR token;
        GdiplusStartup(&token, &input, nullptr);
        WNDCLASSW kind = {};
        kind.lpfnWndProc = handle;
        kind.hInstance = GetModuleHandleW(nullptr);
        kind.lpszClassName = L"TeknikalDivePointer";
        RegisterClassW(&kind);
        arrow.window = make_overlay(L"Teknikal Dive Pointer");
        ring.window = make_overlay(L"Teknikal Dive Ring");
        SetEvent(ready);
        MSG message;
        while (GetMessageW(&message, nullptr, 0, 0) > 0) DispatchMessageW(&message);
    }).detach();
    WaitForSingleObject(ready, INFINITE);
    CloseHandle(ready);
}

void pointer_say(const char *text, double scale) {
    std::wstring wanted = wide(text);
    run([&] {
        label = wanted;
        text_scale = scale;
        turn_label();
        if (arrow.wanted_alpha > 0) draw_all();
    });
}

void pointer_glide(int32_t x, int32_t y, double seconds) {
    run([&] {
        if (arrow.wanted_alpha == 0) {
            POINT mouse;
            GetCursorPos(&mouse);
            screen_scale = GetDpiForWindow(arrow.window) / 96.0;
            tip = {mouse.x + (LONG)(36 * screen_scale), mouse.y + (LONG)(36 * screen_scale)};
            to = tip;
            fade(arrow, 1, 0.12);
        }
        from = tip;
        to = {x, y};
        SetWindowPos(arrow.window, nullptr, x, y, 0, 0, SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
        screen_scale = GetDpiForWindow(arrow.window) / 96.0;
        turn_label();
        glide_began = GetTickCount64();
        glide_time = std::max(seconds, 0.001);
        move_on();
    });
}

void pointer_where(int32_t *x, int32_t *y) {
    POINT now;
    GetCursorPos(&now);
    run([&] {
        if (arrow.wanted_alpha > 0) now = tip;
    });
    *x = now.x;
    *y = now.y;
}

void pointer_mark(Area area) {
    run([&] {
        marked = {area.left, area.top, area.right, area.bottom};
        fade(ring, 1, 0.08);
        draw_ring();
        move_on();
    });
}

void pointer_unmark(void) {
    run([] {
        fade(ring, 0, 0.5);
        move_on();
    });
}

void pointer_press(void) {
    run([] {
        pressed_at = GetTickCount64();
        move_on();
    });
}

void pointer_leave(void) {
    run([] {
        fade(arrow, 0, 0.3);
        fade(ring, 0, 0.3);
        move_on();
    });
}

void pointer_leave_picture(bool is_left) {
    run([&] {
        DWORD wanted = is_left ? WDA_EXCLUDEFROMCAPTURE : WDA_NONE;
        SetWindowDisplayAffinity(arrow.window, wanted);
        SetWindowDisplayAffinity(ring.window, wanted);
    });
}
