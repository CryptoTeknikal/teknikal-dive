#include <windows.h>

#include <shlobj.h>
#include <shobjidl.h>
#include <wrl/client.h>

#include "cwindows.h"
#include "text.h"
#include "windows_list.h"

#pragma comment(lib, "ole32.lib")
#pragma comment(lib, "shell32.lib")

using Microsoft::WRL::ComPtr;

static std::string shown(IShellItem *item, SIGDN form) {
    PWSTR text = nullptr;
    if (FAILED(item->GetDisplayName(form, &text))) return "";
    std::string made = narrow(text, (int)wcslen(text));
    CoTaskMemFree(text);
    return made;
}

static void claim_foreground() {
    INPUT nothing = {INPUT_MOUSE};
    nothing.mi.dwExtraInfo = 0x44495645;
    SendInput(1, &nothing, sizeof nothing);
    AllowSetForegroundWindow(ASFW_ANY);
}

void apps_list(void *context, OnApp on_app) {
    ComPtr<IShellItem> folder;
    ComPtr<IEnumShellItems> items;
    if (FAILED(SHGetKnownFolderItem(FOLDERID_AppsFolder, KF_FLAG_DEFAULT, nullptr, IID_PPV_ARGS(&folder)))) return;
    if (FAILED(folder->BindToHandler(nullptr, BHID_EnumItems, IID_PPV_ARGS(&items)))) return;
    ComPtr<IShellItem> item;
    while (items->Next(1, item.ReleaseAndGetAddressOf(), nullptr) == S_OK) {
        std::string name = shown(item.Get(), SIGDN_NORMALDISPLAY);
        std::string id = shown(item.Get(), SIGDN_PARENTRELATIVEPARSING);
        if (!name.empty() && !id.empty()) on_app(context, name.c_str(), id.c_str());
    }
}

void apps_running(void *context, OnApp on_app) {
    each_window([&](HWND window) {
        DWORD process = window_process(window);
        LONG_PTR style = GetWindowLongPtrW(window, GWL_EXSTYLE);
        bool is_shown_here = is_shown(window) || (IsWindowVisible(window) && IsIconic(window));
        if (!is_shown_here || (style & WS_EX_TOOLWINDOW) || process == GetCurrentProcessId()) return true;
        if (window_title(window).empty()) return true;
        std::string name = narrow(process_name(process_path(process)));
        on_app(context, name.c_str(), std::to_string((unsigned long long)(uintptr_t)window).c_str());
        return true;
    });
}

bool apps_start(const char *id) {
    claim_foreground();
    return (INT_PTR)ShellExecuteW(
               nullptr, L"open", (L"shell:AppsFolder\\" + wide(id)).c_str(), nullptr, nullptr, SW_SHOWNORMAL) > 32;
}

bool apps_show(const char *id) {
    HWND window = (HWND)(uintptr_t)strtoull(id, nullptr, 10);
    if (!IsWindow(window)) return false;
    claim_foreground();
    if (IsIconic(window)) ShowWindow(window, SW_RESTORE);
    return SetForegroundWindow(window);
}

bool apps_is_front(const char *id) {
    HWND window = (HWND)(uintptr_t)strtoull(id, nullptr, 10);
    return GetAncestor(GetForegroundWindow(), GA_ROOTOWNER) == GetAncestor(window, GA_ROOTOWNER);
}

bool apps_open(const char *address) {
    claim_foreground();
    return (INT_PTR)ShellExecuteW(nullptr, L"open", wide(address).c_str(), nullptr, nullptr, SW_SHOWNORMAL) > 32;
}
