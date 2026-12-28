#include "ui.h"

#include <windows.h>

#include <WebView2.h>
#include <WebView2EnvironmentOptions.h>
#include <dwmapi.h>
#include <shellapi.h>
#include <wrl/client.h>
#include <wrl/event.h>

#include <algorithm>
#include <functional>
#include <string>
#include <thread>
#include <vector>

#include "text.h"
#include "windows_list.h"

#pragma comment(lib, "advapi32.lib")
#pragma comment(lib, "dwmapi.lib")
#pragma comment(lib, "gdi32.lib")
#pragma comment(lib, "ole32.lib")
#pragma comment(lib, "shell32.lib")
#pragma comment(lib, "user32.lib")
#pragma comment(lib, "version.lib")

using Microsoft::WRL::Callback;
using Microsoft::WRL::ComPtr;

static const UINT run_message = WM_APP + 1, tray_message = WM_APP + 2;
static const UINT_PTR drag_timer = 1, hotkey_timer = 2, reopen_timer = 3, watch_timer = 4;
static const COLORREF card = RGB(0x12, 0x14, 0x1A), edge = RGB(0x3A, 0x3C, 0x42);

struct Page {
    HWND window = nullptr;
    std::wstring name;
    ComPtr<ICoreWebView2Controller> controller;
    ComPtr<ICoreWebView2> view;
    std::vector<std::wstring> waiting;
    bool is_loaded = false;
};

static OnMessage tell;
static HWND host;
static Page bar, settings;
static std::wstring pages_folder;
static ComPtr<ICoreWebView2Environment> environment;
static NOTIFYICONDATAW tray = {sizeof tray};
static POINT grip;
static uint16_t hotkey_code;
static std::wstring data_folder;
static int attempt, looks;
static bool is_tray_listening, is_settings_wanted;

static void run(const std::function<void()> &work) { SendMessageW(host, run_message, 0, (LPARAM)&work); }

static Page &page_of(HWND window) { return window == bar.window ? bar : settings; }

static void fill(Page &page) {
    RECT area;
    GetClientRect(page.window, &area);
    if (page.controller) page.controller->put_Bounds(area);
}

static void deliver(Page &page, const std::wstring &json) {
    if (page.is_loaded)
        page.view->PostWebMessageAsJson(json.c_str());
    else
        page.waiting.push_back(json);
}

static void show_settings() {
    is_settings_wanted = !settings.is_loaded;
    if (is_settings_wanted) return;
    ShowWindow(settings.window, SW_SHOWNORMAL);
    SetForegroundWindow(settings.window);
}

static void drag() {
    POINT now;
    GetCursorPos(&now);
    if (now.x != grip.x || now.y != grip.y)
        tell(("{\"do\":\"dragged\",\"x\":" + std::to_string(now.x - grip.x) + ",\"y\":" + std::to_string(now.y - grip.y) +
              "}")
                 .c_str());
    grip = now;
    if (GetAsyncKeyState(GetSystemMetrics(SM_SWAPBUTTON) ? VK_RBUTTON : VK_LBUTTON) < 0) return;
    KillTimer(bar.window, drag_timer);
    tell("{\"do\":\"dropped\"}");
}

static HRESULT received(ICoreWebView2WebMessageReceivedEventArgs *arguments) {
    LPWSTR json = nullptr;
    if (FAILED(arguments->get_WebMessageAsJson(&json))) return S_OK;
    std::wstring message = json;
    CoTaskMemFree(json);
    if (message == L"\"press\"")
        GetCursorPos(&grip);
    else if (message == L"\"drag\"")
        SetTimer(bar.window, drag_timer, 8, nullptr);
    else
        tell(narrow(message).c_str());
    return S_OK;
}

static void reopen_soon() {
    attempt++;
    for (Page *page : {&bar, &settings}) {
        if (page->controller) page->controller->Close();
        page->controller.Reset();
        page->view.Reset();
        page->waiting.clear();
        page->is_loaded = false;
    }
    environment.Reset();
    KillTimer(host, watch_timer);
    SetTimer(host, reopen_timer, 500, nullptr);
}

static HRESULT failed(Page &page, ICoreWebView2ProcessFailedEventArgs *arguments) {
    COREWEBVIEW2_PROCESS_FAILED_KIND kind;
    arguments->get_ProcessFailedKind(&kind);
    if (kind == COREWEBVIEW2_PROCESS_FAILED_KIND_BROWSER_PROCESS_EXITED) reopen_soon();
    if (kind == COREWEBVIEW2_PROCESS_FAILED_KIND_RENDER_PROCESS_EXITED) page.view->Reload();
    return S_OK;
}

static void load(Page &page) { page.view->Navigate((L"https://dive.example/" + page.name + L".html").c_str()); }

static void open_view(Page &page);

static void look_again() {
    static const int most_looks = 4;
    if (++looks == most_looks * (attempt + 1)) return reopen_soon();
    if (looks % 2 == 0) return;
    for (Page *page : {&bar, &settings})
        if (page->view && !page->is_loaded) load(*page);
}

static void set_up(Page &page) {
    ComPtr<ICoreWebView2Settings> options;
    page.view->get_Settings(&options);
    options->put_AreDefaultContextMenusEnabled(FALSE);
    options->put_IsStatusBarEnabled(FALSE);
    options->put_IsZoomControlEnabled(FALSE);
    options->put_AreDevToolsEnabled(FALSE);
    ComPtr<ICoreWebView2Settings3> keys;
    if (SUCCEEDED(options.As(&keys))) keys->put_AreBrowserAcceleratorKeysEnabled(FALSE);
    ComPtr<ICoreWebView2_3> mapped;
    if (SUCCEEDED(page.view.As(&mapped)))
        mapped->SetVirtualHostNameToFolderMapping(
            L"dive.example", pages_folder.c_str(), COREWEBVIEW2_HOST_RESOURCE_ACCESS_KIND_DENY_CORS);
    EventRegistrationToken token;
    page.view->add_WebMessageReceived(
        Callback<ICoreWebView2WebMessageReceivedEventHandler>(
            [](ICoreWebView2 *, ICoreWebView2WebMessageReceivedEventArgs *arguments) { return received(arguments); })
            .Get(),
        &token);
    page.view->add_NavigationCompleted(
        Callback<ICoreWebView2NavigationCompletedEventHandler>(
            [&page](ICoreWebView2 *, ICoreWebView2NavigationCompletedEventArgs *arguments) {
                BOOL is_success = FALSE;
                arguments->get_IsSuccess(&is_success);
                if (!is_success) return S_OK;
                bool is_first = !page.is_loaded;
                page.is_loaded = true;
                if (&page == &bar && is_first) open_view(settings);
                if (bar.is_loaded && settings.is_loaded) KillTimer(host, watch_timer);
                for (const std::wstring &json : page.waiting) page.view->PostWebMessageAsJson(json.c_str());
                page.waiting.clear();
                if (&page == &settings && is_settings_wanted) show_settings();
                tell(("{\"do\":\"loaded\",\"page\":\"" + narrow(page.name) + "\"}").c_str());
                return S_OK;
            })
            .Get(),
        &token);
    page.view->add_ProcessFailed(
        Callback<ICoreWebView2ProcessFailedEventHandler>(
            [&page](ICoreWebView2 *, ICoreWebView2ProcessFailedEventArgs *arguments) { return failed(page, arguments); })
            .Get(),
        &token);
    page.view->add_PermissionRequested(
        Callback<ICoreWebView2PermissionRequestedEventHandler>(
            [](ICoreWebView2 *, ICoreWebView2PermissionRequestedEventArgs *arguments) {
                COREWEBVIEW2_PERMISSION_KIND kind;
                arguments->get_PermissionKind(&kind);
                bool is_microphone = kind == COREWEBVIEW2_PERMISSION_KIND_MICROPHONE;
                return arguments->put_State(
                    is_microphone ? COREWEBVIEW2_PERMISSION_STATE_ALLOW : COREWEBVIEW2_PERMISSION_STATE_DENY);
            })
            .Get(),
        &token);
    fill(page);
    page.controller->put_IsVisible(IsWindowVisible(page.window));
    load(page);
}

static void open_view(Page &page) {
    HRESULT begun = environment->CreateCoreWebView2Controller(
        page.window, Callback<ICoreWebView2CreateCoreWebView2ControllerCompletedHandler>(
                         [&page, mine = attempt](HRESULT result, ICoreWebView2Controller *controller) {
                             if (mine != attempt) {
                                 if (controller) controller->Close();
                                 return S_OK;
                             }
                             if (FAILED(result) || !controller) {
                                 reopen_soon();
                                 return S_OK;
                             }
                             page.controller = controller;
                             ComPtr<ICoreWebView2Controller2> colored;
                             if (SUCCEEDED(page.controller.As(&colored)) && &page == &bar)
                                 colored->put_DefaultBackgroundColor({255, GetRValue(card), GetGValue(card), GetBValue(card)});
                             page.controller->get_CoreWebView2(&page.view);
                             set_up(page);
                             return S_OK;
                         })
                         .Get());
    if (FAILED(begun)) reopen_soon();
}

static std::wstring browser_arguments() {
    std::wstring wanted = L"--autoplay-policy=no-user-gesture-required";
    wchar_t more[1024];
    DWORD length = GetEnvironmentVariableW(L"DIVE_BROWSER_ARGUMENTS", more, 1024);
    return length && length < 1024 ? wanted + L" " + more : wanted;
}

static bool open_pages() {
    ComPtr<CoreWebView2EnvironmentOptions> options = Microsoft::WRL::Make<CoreWebView2EnvironmentOptions>();
    options->put_AdditionalBrowserArguments(browser_arguments().c_str());
    looks = 0;
    SetTimer(host, watch_timer, 3000, nullptr);
    return SUCCEEDED(CreateCoreWebView2EnvironmentWithOptions(
        nullptr, data_folder.c_str(), options.Get(),
        Callback<ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler>(
            [mine = attempt](HRESULT result, ICoreWebView2Environment *made) {
                if (mine != attempt) return S_OK;
                if (FAILED(result) || !made) {
                    reopen_soon();
                    return S_OK;
                }
                environment = made;
                open_view(bar);
                return S_OK;
            })
            .Get()));
}

static void open_menu() {
    HMENU menu = CreatePopupMenu();
    AppendMenuW(menu, MF_STRING, 1, is_tray_listening ? L"Stop Listening" : L"Listen");
    AppendMenuW(menu, MF_STRING, 2, L"Show Bar");
    AppendMenuW(menu, MF_STRING, 3, L"New Session");
    AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
    AppendMenuW(menu, MF_STRING, 4, L"Settings...");
    AppendMenuW(menu, MF_STRING | MF_GRAYED, 0, tray.szTip);
    AppendMenuW(menu, MF_STRING, 5, L"Quit");
    POINT point;
    GetCursorPos(&point);
    SetForegroundWindow(host);
    static const char *const names[] = {"", "listen", "bar", "session", "settings", "quit"};
    int chosen = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON, point.x, point.y, 0, host, nullptr);
    DestroyMenu(menu);
    if (chosen) tell((std::string("{\"do\":\"") + names[chosen] + "\"}").c_str());
}

static void watch_hotkey() {
    if (GetAsyncKeyState(hotkey_code) < 0) return;
    KillTimer(host, hotkey_timer);
    tell("{\"do\":\"released\"}");
}

static LRESULT CALLBACK handle(HWND window, UINT message, WPARAM word, LPARAM extra) {
    switch (message) {
        case run_message: (*(const std::function<void()> *)extra)(); return 0;
        case tray_message:
            if (LOWORD(extra) == WM_LBUTTONUP) tell("{\"do\":\"bar\"}");
            if (LOWORD(extra) == WM_RBUTTONUP) open_menu();
            return 0;
        case WM_HOTKEY:
            tell("{\"do\":\"pressed\"}");
            SetTimer(host, hotkey_timer, 15, nullptr);
            return 0;
        case WM_TIMER:
            if (word == drag_timer) drag();
            if (word == hotkey_timer) watch_hotkey();
            if (word == watch_timer) look_again();
            if (word == reopen_timer) {
                KillTimer(host, reopen_timer);
                if (!open_pages()) reopen_soon();
            }
            return 0;
        case WM_SHOWWINDOW: {
            Page &page = page_of(window);
            if (page.controller) page.controller->put_IsVisible(word != FALSE);
            break;
        }
        case WM_SIZE: fill(page_of(window)); return 0;
        case WM_MOVE: {
            Page &page = page_of(window);
            if (page.controller) page.controller->NotifyParentWindowPositionChanged();
            return 0;
        }
        case WM_SETFOCUS: {
            Page &page = page_of(window);
            if (page.controller) page.controller->MoveFocus(COREWEBVIEW2_MOVE_FOCUS_REASON_PROGRAMMATIC);
            return 0;
        }
        case WM_MOUSEACTIVATE:
            if (window == bar.window) return MA_NOACTIVATE;
            break;
        case WM_DPICHANGED:
            if (window == settings.window) {
                const RECT &area = *(const RECT *)extra;
                SetWindowPos(
                    window, nullptr, area.left, area.top, area.right - area.left, area.bottom - area.top,
                    SWP_NOZORDER | SWP_NOACTIVATE);
            }
            return 0;
        case WM_DISPLAYCHANGE:
        case WM_SETTINGCHANGE:
            if (window == bar.window) tell("{\"do\":\"screens\"}");
            break;
        case WM_CLOSE: ShowWindow(window, SW_HIDE); return 0;
        case WM_QUERYENDSESSION: return TRUE;
    }
    return DefWindowProcW(window, message, word, extra);
}

static HWND make(const wchar_t *title, DWORD style, DWORD extended, int width, int height) {
    static const ATOM kind = [] {
        WNDCLASSEXW made = {sizeof made};
        made.lpfnWndProc = handle;
        made.hInstance = GetModuleHandleW(nullptr);
        made.hCursor = LoadCursorW(nullptr, IDC_ARROW);
        made.hIcon = LoadIconW(made.hInstance, MAKEINTRESOURCEW(1));
        made.hbrBackground = CreateSolidBrush(card);
        made.lpszClassName = L"TeknikalDive";
        return RegisterClassExW(&made);
    }();
    return CreateWindowExW(
        extended, MAKEINTATOM(kind), title, style, CW_USEDEFAULT, CW_USEDEFAULT, width, height, nullptr, nullptr,
        GetModuleHandleW(nullptr), nullptr);
}

static void make_bar() {
    bar.name = L"bar";
    bar.window =
        make(L"Teknikal Dive Bar", WS_POPUP | WS_CLIPCHILDREN, WS_EX_TOPMOST | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE, 460, 58);
    DWM_WINDOW_CORNER_PREFERENCE corners = DWMWCP_ROUND;
    DwmSetWindowAttribute(bar.window, DWMWA_WINDOW_CORNER_PREFERENCE, &corners, sizeof corners);
    DwmSetWindowAttribute(bar.window, DWMWA_BORDER_COLOR, &edge, sizeof edge);
}

static void make_settings() {
    settings.name = L"settings";
    settings.window = make(L"Teknikal Dive", WS_OVERLAPPEDWINDOW & ~WS_MAXIMIZEBOX, 0, 520, 850);
    UINT scale = GetDpiForWindow(settings.window);
    RECT work;
    SystemParametersInfoW(SPI_GETWORKAREA, 0, &work, 0);
    int width = MulDiv(520, scale, 96), height = std::min(MulDiv(850, scale, 96), (int)(work.bottom - work.top));
    SetWindowPos(
        settings.window, nullptr, work.left + (work.right - work.left - width) / 2,
        work.top + (work.bottom - work.top - height) / 2, width, height, SWP_NOZORDER | SWP_NOACTIVATE);
}

static void make_tray(const std::wstring &title) {
    tray.hWnd = host;
    tray.uID = 1;
    tray.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
    tray.uCallbackMessage = tray_message;
    tray.hIcon = LoadIconW(GetModuleHandleW(nullptr), MAKEINTRESOURCEW(1));
    if (!tray.hIcon) tray.hIcon = LoadIconW(nullptr, IDI_APPLICATION);
    wcsncpy_s(tray.szTip, title.c_str(), _TRUNCATE);
    Shell_NotifyIconW(NIM_ADD, &tray);
}

static void loop(std::wstring data, std::wstring title, HANDLE ready, bool *is_started) {
    CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    host = make(L"Teknikal Dive Host", WS_POPUP, WS_EX_TOOLWINDOW, 0, 0);
    make_bar();
    make_settings();
    SetEnvironmentVariableW(L"WEBVIEW2_DEFAULT_BACKGROUND_COLOR", L"FF12141A");
    data_folder = data;
    *is_started = open_pages();
    if (*is_started) make_tray(title);
    SetEvent(ready);
    MSG message;
    while (GetMessageW(&message, nullptr, 0, 0) > 0) {
        TranslateMessage(&message);
        DispatchMessageW(&message);
    }
}

bool ui_start(const char *pages, const char *data, const char *title, OnMessage on_message) {
    tell = on_message;
    pages_folder = wide(pages);
    HANDLE ready = CreateEventW(nullptr, TRUE, FALSE, nullptr);
    static bool is_started = false;
    std::thread(loop, wide(data), wide(title), ready, &is_started).detach();
    WaitForSingleObject(ready, INFINITE);
    CloseHandle(ready);
    return is_started;
}

void ui_post(UiPage page, const char *json) {
    std::wstring message = wide(json);
    run([&] { deliver(page == UI_BAR ? bar : settings, message); });
}

void ui_place_bar(Area area) {
    run([&] {
        SetWindowPos(
            bar.window, HWND_TOPMOST, area.left, area.top, area.right - area.left, area.bottom - area.top, SWP_NOACTIVATE);
    });
}

void ui_show_bar(bool is_shown) {
    run([&] { ShowWindow(bar.window, is_shown ? SW_SHOWNOACTIVATE : SW_HIDE); });
}

void ui_open_settings(void) {
    run(show_settings);
}

void ui_work_areas(void *context, OnArea on_area) {
    struct Asked {
        void *context;
        OnArea on_area;
    } asked = {context, on_area};
    EnumDisplayMonitors(
        nullptr, nullptr,
        [](HMONITOR monitor, HDC, LPRECT, LPARAM extra) -> BOOL {
            MONITORINFO found = {sizeof found};
            const Asked &asked = *(const Asked *)extra;
            if (GetMonitorInfoW(monitor, &found))
                asked.on_area(
                    asked.context, {found.rcWork.left, found.rcWork.top, found.rcWork.right, found.rcWork.bottom});
            return TRUE;
        },
        (LPARAM)&asked);
}

void ui_set_tray(bool is_listening) {
    run([&] { is_tray_listening = is_listening; });
}

bool ui_use_hotkey(uint32_t modifiers, uint16_t code) {
    bool is_ours = false;
    run([&] {
        UnregisterHotKey(host, 1);
        hotkey_code = code;
        is_ours = RegisterHotKey(host, 1, modifiers | MOD_NOREPEAT, code);
    });
    return is_ours;
}

void ui_step_aside(bool is_aside) {
    run([&] {
        LONG_PTR style = GetWindowLongPtrW(bar.window, GWL_EXSTYLE);
        LONG_PTR through = WS_EX_TRANSPARENT | WS_EX_LAYERED;
        SetWindowLongPtrW(bar.window, GWL_EXSTYLE, is_aside ? style | through : style & ~through);
        if (is_aside) SetLayeredWindowAttributes(bar.window, 0, 255, LWA_ALPHA);
    });
}

void ui_leave_picture(bool is_left) {
    run([&] { SetWindowDisplayAffinity(bar.window, is_left ? WDA_EXCLUDEFROMCAPTURE : WDA_NONE); });
    if (is_left) {
        DwmFlush();
        DwmFlush();
    }
}

void ui_take_keys(void) {
    run([] { SetForegroundWindow(bar.window); });
}

void ui_give_keys_back(void) {
    run([] {
        DWORD process = 0;
        GetWindowThreadProcessId(GetForegroundWindow(), &process);
        if (process == GetCurrentProcessId()) SetForegroundWindow(front_window());
    });
}

void ui_say(const char *title, const char *text) {
    MessageBoxW(nullptr, wide(text).c_str(), wide(title).c_str(), MB_OK | MB_ICONINFORMATION);
}

bool ui_is_only(void) {
    CreateMutexW(nullptr, FALSE, L"Local\\TeknikalDive");
    if (GetLastError() != ERROR_ALREADY_EXISTS) return true;
    HWND first = nullptr;
    for (int tries = 0; tries < 100 && !first; tries++) {
        first = FindWindowW(L"TeknikalDive", L"Teknikal Dive Host");
        if (!first) Sleep(100);
    }
    if (first) PostMessageW(first, tray_message, 0, WM_LBUTTONUP);
    return false;
}

void ui_stop(void) {
    run([] { Shell_NotifyIconW(NIM_DELETE, &tray); });
}
