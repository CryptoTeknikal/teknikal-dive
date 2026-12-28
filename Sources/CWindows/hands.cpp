#include <windows.h>

#include <imm.h>

#include <vector>

#include "cwindows.h"

#pragma comment(lib, "imm32.lib")

static const ULONG_PTR mark = 0x44495645;

static bool send(std::vector<INPUT> inputs) {
    return SendInput((UINT)inputs.size(), inputs.data(), sizeof(INPUT)) == inputs.size();
}

static INPUT mouse(DWORD flags, DWORD data = 0) {
    INPUT input = {INPUT_MOUSE};
    input.mi.dwFlags = flags;
    input.mi.mouseData = data;
    input.mi.dwExtraInfo = mark;
    return input;
}

static INPUT key(WORD code, WORD unit, DWORD flags) {
    INPUT input = {INPUT_KEYBOARD};
    input.ki.wVk = code;
    input.ki.wScan = unit;
    input.ki.dwFlags = flags;
    input.ki.dwExtraInfo = mark;
    return input;
}

static bool is_extended(WORD code) {
    return (code >= VK_PRIOR && code <= VK_DOWN) || code == VK_INSERT || code == VK_DELETE || code == VK_LWIN;
}

void hands_cursor(int32_t *x, int32_t *y) {
    POINT point = {};
    GetCursorPos(&point);
    *x = point.x;
    *y = point.y;
}

void hands_put_cursor(int32_t x, int32_t y) { SetCursorPos(x, y); }

bool hands_move(int32_t x, int32_t y) {
    int left = GetSystemMetrics(SM_XVIRTUALSCREEN), top = GetSystemMetrics(SM_YVIRTUALSCREEN);
    int width = GetSystemMetrics(SM_CXVIRTUALSCREEN), height = GetSystemMetrics(SM_CYVIRTUALSCREEN);
    INPUT input = mouse(MOUSEEVENTF_MOVE | MOUSEEVENTF_ABSOLUTE | MOUSEEVENTF_VIRTUALDESK);
    input.mi.dx = MulDiv(x - left, 65536, width) + 32768 / width;
    input.mi.dy = MulDiv(y - top, 65536, height) + 32768 / height;
    return send({input});
}

bool hands_button(HandButton button, bool is_down) {
    bool is_left = (button == HAND_LEFT) != (GetSystemMetrics(SM_SWAPBUTTON) != 0);
    DWORD down = is_left ? MOUSEEVENTF_LEFTDOWN : MOUSEEVENTF_RIGHTDOWN;
    DWORD up = is_left ? MOUSEEVENTF_LEFTUP : MOUSEEVENTF_RIGHTUP;
    return send({mouse(is_down ? down : up)});
}

bool hands_wheel(int32_t notches) { return send({mouse(MOUSEEVENTF_WHEEL, (DWORD)(notches * WHEEL_DELTA))}); }

static bool is_composing(HWND window) {
    static const WPARAM is_open = 0x0005;
    DWORD_PTR answer = 0;
    HWND editor = ImmGetDefaultIMEWnd(window);
    return editor && SendMessageTimeoutW(editor, WM_IME_CONTROL, is_open, 0, SMTO_ABORTIFHUNG, 100, &answer) && answer;
}

static std::vector<INPUT> as_keys(uint16_t unit) {
    static const BYTE shift = 1;
    HWND front = GetForegroundWindow();
    HKL layout = GetKeyboardLayout(GetWindowThreadProcessId(front, nullptr));
    SHORT found = VkKeyScanExW(unit, layout);
    WORD code = LOBYTE(found);
    bool is_dead = MapVirtualKeyExW(code, MAPVK_VK_TO_CHAR, layout) & 0x80000000;
    bool is_flipped = (GetKeyState(VK_CAPITAL) & 1) && IsCharAlphaW(unit);
    if (found == -1 || (HIBYTE(found) & ~shift) || is_dead || is_flipped || is_composing(front)) return {};
    WORD scan = (WORD)MapVirtualKeyExW(code, MAPVK_VK_TO_VSC, layout);
    std::vector<INPUT> inputs = {key(code, scan, 0), key(code, scan, KEYEVENTF_KEYUP)};
    if (HIBYTE(found) & shift) {
        WORD held = (WORD)MapVirtualKeyW(VK_SHIFT, MAPVK_VK_TO_VSC);
        inputs.insert(inputs.begin(), key(VK_SHIFT, held, 0));
        inputs.push_back(key(VK_SHIFT, held, KEYEVENTF_KEYUP));
    }
    return inputs;
}

int32_t hands_write(const uint16_t *units, int32_t count) {
    std::vector<INPUT> inputs = count == 1 ? as_keys(units[0]) : std::vector<INPUT>();
    if (!inputs.empty()) return send(inputs) ? 6 : -1;
    for (int32_t index = 0; index < count; index++) {
        inputs.push_back(key(0, units[index], KEYEVENTF_UNICODE));
        inputs.push_back(key(0, units[index], KEYEVENTF_UNICODE | KEYEVENTF_KEYUP));
    }
    return send(inputs) ? 40 : -1;
}

bool hands_key(uint16_t code, bool is_down) {
    WORD scan = (WORD)MapVirtualKeyW(code, MAPVK_VK_TO_VSC);
    DWORD flags = (is_extended(code) ? KEYEVENTF_EXTENDEDKEY : 0) | (is_down ? 0 : KEYEVENTF_KEYUP);
    return send({key(code, scan, flags)});
}

uint16_t hands_code(uint16_t character) {
    SHORT found = VkKeyScanW(character);
    return found == -1 ? 0 : (uint16_t)LOBYTE(found);
}
