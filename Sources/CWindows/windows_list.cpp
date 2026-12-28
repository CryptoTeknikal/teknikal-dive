#include "windows_list.h"

#include <dwmapi.h>

#include <vector>

#pragma comment(lib, "dwmapi.lib")
#pragma comment(lib, "user32.lib")
#pragma comment(lib, "version.lib")

void each_window(const std::function<bool(HWND)> &visit) {
    EnumWindows(
        [](HWND window, LPARAM context) -> BOOL {
            return (*(const std::function<bool(HWND)> *)context)(window);
        },
        (LPARAM)&visit);
}

static DWORD direct_process(HWND window) {
    DWORD process = 0;
    GetWindowThreadProcessId(window, &process);
    return process;
}

DWORD window_process(HWND window) {
    DWORD process = direct_process(window);
    wchar_t kind[64] = L"";
    GetClassNameW(window, kind, 64);
    if (wcscmp(kind, L"ApplicationFrameWindow") != 0) return process;
    HWND inner = FindWindowExW(window, nullptr, L"Windows.UI.Core.CoreWindow", nullptr);
    return inner ? direct_process(inner) : process;
}

std::wstring window_title(HWND window) {
    wchar_t title[512];
    return std::wstring(title, GetWindowTextW(window, title, 512));
}

std::wstring process_path(DWORD process) {
    HANDLE handle = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, process);
    if (!handle) return L"";
    wchar_t path[1024];
    DWORD size = 1024;
    bool is_known = QueryFullProcessImageNameW(handle, 0, path, &size);
    CloseHandle(handle);
    return is_known ? std::wstring(path, size) : L"";
}

static std::wstring description(const std::wstring &path) {
    DWORD unused = 0, size = GetFileVersionInfoSizeW(path.c_str(), &unused);
    if (!size) return L"";
    std::vector<char> data(size);
    if (!GetFileVersionInfoW(path.c_str(), 0, size, data.data())) return L"";
    struct Language {
        WORD language, page;
    } *languages = nullptr;
    UINT length = 0;
    if (!VerQueryValueW(data.data(), L"\\VarFileInfo\\Translation", (void **)&languages, &length) || !length) return L"";
    wchar_t query[64];
    swprintf_s(query, L"\\StringFileInfo\\%04x%04x\\FileDescription", languages->language, languages->page);
    wchar_t *text = nullptr;
    if (!VerQueryValueW(data.data(), query, (void **)&text, &length) || !length) return L"";
    return text;
}

std::wstring process_name(const std::wstring &path) {
    std::wstring name = description(path);
    if (name.empty()) name = path.substr(path.find_last_of(L'\\') + 1);
    size_t end = name.size() > 4 ? name.size() - 4 : 0;
    return end && _wcsicmp(name.c_str() + end, L".exe") == 0 ? name.substr(0, end) : name;
}

HWND front_window() {
    HWND front = GetForegroundWindow();
    if (front && direct_process(front) != GetCurrentProcessId()) return front;
    front = nullptr;
    each_window([&](HWND window) {
        bool is_tool = GetWindowLongPtrW(window, GWL_EXSTYLE) & (WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE);
        if (is_tool || !is_shown(window) || direct_process(window) == GetCurrentProcessId()) return true;
        if (window_title(window).empty()) return true;
        front = window;
        return false;
    });
    return front;
}

HWND main_window() {
    HWND front = front_window(), owner = front ? GetAncestor(front, GA_ROOTOWNER) : nullptr;
    return owner && is_shown(owner) && IsWindowEnabled(owner) ? owner : front;
}

bool is_shown(HWND window) {
    BOOL is_cloaked = FALSE;
    DwmGetWindowAttribute(window, DWMWA_CLOAKED, &is_cloaked, sizeof is_cloaked);
    RECT area;
    return IsWindowVisible(window) && !IsIconic(window) && !is_cloaked && GetWindowRect(window, &area) &&
           !IsRectEmpty(&area);
}
