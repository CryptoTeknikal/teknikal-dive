#include <windows.h>

#include <stdlib.h>

#include <thread>

#include "ui.h"

static const ULONG_PTR mark = 0x44495645;
static const int enough_movement = 70;

static OnMessage tell;
static POINT last;
static int moved;
static ULONGLONG moved_since, last_escape;

static bool is_own(HWND window) {
    DWORD process = 0;
    GetWindowThreadProcessId(GetAncestor(window, GA_ROOT), &process);
    return process == GetCurrentProcessId();
}

static void took_over() { tell("{\"do\":\"hold\"}"); }

static void saw_movement(POINT now) {
    ULONGLONG time = GetTickCount64();
    if (time - moved_since > 1000) {
        moved_since = time;
        moved = 0;
    }
    moved += abs(now.x - last.x) + abs(now.y - last.y);
    if (moved <= enough_movement) return;
    moved = 0;
    took_over();
}

static LRESULT CALLBACK saw_mouse(int code, WPARAM message, LPARAM extra) {
    const MSLLHOOKSTRUCT &event = *(const MSLLHOOKSTRUCT *)extra;
    if (code == HC_ACTION) {
        bool is_users = event.dwExtraInfo != mark && !is_own(WindowFromPoint(event.pt));
        if (is_users && message == WM_MOUSEMOVE) saw_movement(event.pt);
        if (is_users && (message == WM_LBUTTONDOWN || message == WM_RBUTTONDOWN || message == WM_MOUSEWHEEL)) took_over();
        last = event.pt;
    }
    return CallNextHookEx(nullptr, code, message, extra);
}

static LRESULT CALLBACK saw_key(int code, WPARAM message, LPARAM extra) {
    const KBDLLHOOKSTRUCT &event = *(const KBDLLHOOKSTRUCT *)extra;
    bool is_down = message == WM_KEYDOWN || message == WM_SYSKEYDOWN;
    if (code == HC_ACTION && is_down && event.dwExtraInfo != mark) {
        if (event.vkCode == VK_ESCAPE) {
            ULONGLONG time = GetTickCount64();
            if (time - last_escape < 1000) tell("{\"do\":\"stop\"}");
            last_escape = time;
        } else if (!is_own(GetForegroundWindow())) {
            took_over();
        }
    }
    return CallNextHookEx(nullptr, code, message, extra);
}

bool watch_user(OnMessage on_message) {
    tell = on_message;
    HANDLE ready = CreateEventW(nullptr, TRUE, FALSE, nullptr);
    static bool is_watching = false;
    std::thread([ready] {
        GetCursorPos(&last);
        HHOOK mouse = SetWindowsHookExW(WH_MOUSE_LL, saw_mouse, GetModuleHandleW(nullptr), 0);
        HHOOK keys = SetWindowsHookExW(WH_KEYBOARD_LL, saw_key, GetModuleHandleW(nullptr), 0);
        is_watching = mouse && keys;
        SetEvent(ready);
        MSG message;
        while (GetMessageW(&message, nullptr, 0, 0) > 0) DispatchMessageW(&message);
    }).detach();
    WaitForSingleObject(ready, INFINITE);
    CloseHandle(ready);
    return is_watching;
}
