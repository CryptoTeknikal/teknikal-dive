#include <windows.h>

#include <objbase.h>
#include <uiautomation.h>
#include <wrl/client.h>

#include <algorithm>
#include <mutex>
#include <string_view>
#include <vector>

#include "cwindows.h"
#include "text.h"
#include "windows_list.h"

#pragma comment(lib, "advapi32.lib")
#pragma comment(lib, "oleaut32.lib")
#pragma comment(lib, "uiautomationcore.lib")

using Microsoft::WRL::ComPtr;
using Node = ComPtr<IUIAutomationElement>;

static const int most_nodes = 3500;

static ComPtr<IUIAutomation> automation;
static ComPtr<IUIAutomationCacheRequest> whole, single;
static std::mutex guard;
static std::vector<Node> kept;

struct Item {
    std::string role, label, value;
    RECT area = {};
    bool is_secure = false, is_focused = false, is_enabled = true;
};

static ComPtr<IUIAutomationCacheRequest> request(TreeScope scope) {
    ComPtr<IUIAutomationCacheRequest> made;
    automation->CreateCacheRequest(&made);
    for (PROPERTYID property :
         {UIA_NamePropertyId, UIA_ControlTypePropertyId, UIA_BoundingRectanglePropertyId, UIA_IsPasswordPropertyId,
          UIA_IsEnabledPropertyId, UIA_HasKeyboardFocusPropertyId, UIA_HelpTextPropertyId, UIA_ValueValuePropertyId,
          UIA_ValueIsReadOnlyPropertyId, UIA_ToggleToggleStatePropertyId, UIA_AriaRolePropertyId,
          UIA_IsInvokePatternAvailablePropertyId, UIA_IsOffscreenPropertyId, UIA_IsTogglePatternAvailablePropertyId,
          UIA_IsValuePatternAvailablePropertyId,
          UIA_SelectionItemIsSelectedPropertyId, UIA_NativeWindowHandlePropertyId})
        made->AddProperty(property);
    ComPtr<IUIAutomationCondition> view;
    automation->get_ControlViewCondition(&view);
    made->put_TreeFilter(view.Get());
    made->put_TreeScope(scope);
    return made;
}

void screen_begin(void) {
    SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    CO_MTA_USAGE_COOKIE cookie;
    CoIncrementMTAUsage(&cookie);
    if (FAILED(CoCreateInstance(__uuidof(CUIAutomation8), nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&automation))))
        return;
    ComPtr<IUIAutomation2> timed;
    if (SUCCEEDED(automation.As(&timed))) {
        timed->put_ConnectionTimeout(1000);
        timed->put_TransactionTimeout(3000);
    }
    whole = request(TreeScope_Subtree);
    single = request(TreeScope_Element);
}

static std::string text(IUIAutomationElement *node, PROPERTYID property) {
    VARIANT value;
    VariantInit(&value);
    std::string made;
    if (SUCCEEDED(node->GetCachedPropertyValue(property, &value)) && value.vt == VT_BSTR && value.bstrVal)
        made = narrow(value.bstrVal, (int)SysStringLen(value.bstrVal));
    VariantClear(&value);
    return made;
}

static bool flag(IUIAutomationElement *node, PROPERTYID property, bool otherwise) {
    VARIANT value;
    VariantInit(&value);
    bool is_known = SUCCEEDED(node->GetCachedPropertyValue(property, &value)) && value.vt == VT_BOOL;
    bool made = is_known ? value.boolVal != VARIANT_FALSE : otherwise;
    VariantClear(&value);
    return made;
}

static std::string state_of(IUIAutomationElement *node, const std::string &role) {
    if (role == "radio" || role == "tab") return flag(node, UIA_SelectionItemIsSelectedPropertyId, false) ? "1" : "0";
    if (!flag(node, UIA_IsTogglePatternAvailablePropertyId, false)) return text(node, UIA_ValueValuePropertyId);
    VARIANT value;
    VariantInit(&value);
    bool is_known = SUCCEEDED(node->GetCachedPropertyValue(UIA_ToggleToggleStatePropertyId, &value));
    return is_known && value.vt == VT_I4 ? std::to_string(value.lVal) : "";
}

static CONTROLTYPEID type_of(IUIAutomationElement *node) {
    CONTROLTYPEID type = 0;
    node->get_CachedControlType(&type);
    return type;
}

static std::string role_of(IUIAutomationElement *node) {
    bool can_write = !flag(node, UIA_ValueIsReadOnlyPropertyId, true);
    switch (type_of(node)) {
        case UIA_ButtonControlTypeId:
        case UIA_SplitButtonControlTypeId: return "button";
        case UIA_HyperlinkControlTypeId: return "link";
        case UIA_EditControlTypeId: {
            std::string aria = text(node, UIA_AriaRolePropertyId);
            if (aria == "searchbox") return "searchfield";
            RECT area = {};
            node->get_CachedBoundingRectangle(&area);
            return area.bottom - area.top > 80 ? "textarea" : "textfield";
        }
        case UIA_DocumentControlTypeId: return can_write ? "textarea" : "";
        case UIA_ComboBoxControlTypeId: return "combobox";
        case UIA_ListItemControlTypeId:
        case UIA_TreeItemControlTypeId:
        case UIA_DataItemControlTypeId: return "row";
        case UIA_TabItemControlTypeId: return "tab";
        case UIA_MenuItemControlTypeId: return "menuitem";
        case UIA_CheckBoxControlTypeId: return "checkbox";
        case UIA_RadioButtonControlTypeId: return "radio";
        case UIA_TextControlTypeId: return "text";
        case UIA_ImageControlTypeId: return "image";
        case UIA_SliderControlTypeId: return "slider";
        case UIA_SpinnerControlTypeId: return "stepper";
        case UIA_HeaderItemControlTypeId: return "button";
        case UIA_GroupControlTypeId:
        case UIA_CustomControlTypeId:
        case UIA_PaneControlTypeId:
            return flag(node, UIA_IsInvokePatternAvailablePropertyId, false) ? "button" : "";
        default: return "";
    }
}

static bool holds_words(const std::string &role) {
    return role == "button" || role == "link" || role == "row" || role == "menuitem" || role == "tab";
}

static std::vector<Node> children(IUIAutomationElement *node) {
    ComPtr<IUIAutomationElementArray> found;
    std::vector<Node> made;
    int count = 0;
    if (FAILED(node->GetCachedChildren(&found)) || !found) return made;
    found->get_Length(&count);
    for (int index = 0; index < count; index++) {
        Node child;
        if (SUCCEEDED(found->GetElement(index, &child)) && child) made.push_back(child);
    }
    return made;
}

static void gather(IUIAutomationElement *node, std::string &words, int &count, int depth) {
    if (depth == 5) return;
    for (Node &child : children(node)) {
        if (count == 6) return;
        std::string name = text(child.Get(), UIA_NamePropertyId);
        if (name.empty()) {
            gather(child.Get(), words, count, depth + 1);
        } else {
            words += (words.empty() ? "" : " ") + name;
            count++;
        }
    }
}

static Item describe(IUIAutomationElement *node) {
    Item item;
    item.role = role_of(node);
    item.label = text(node, UIA_NamePropertyId);
    if (item.label.empty()) item.label = text(node, UIA_HelpTextPropertyId);
    int count = 0;
    if (item.label.empty() && holds_words(item.role)) gather(node, item.label, count, 0);
    item.is_secure = flag(node, UIA_IsPasswordPropertyId, false);
    item.is_focused = flag(node, UIA_HasKeyboardFocusPropertyId, false);
    item.is_enabled = flag(node, UIA_IsEnabledPropertyId, true);
    if (!item.is_secure) item.value = state_of(node, item.role);
    node->get_CachedBoundingRectangle(&item.area);
    return item;
}

static void hand_over(const Item &item, void *context, OnItem on_item) {
    ScreenItem given = {
        item.role.empty() ? "group" : item.role.c_str(),
        item.label.c_str(),
        item.value.c_str(),
        {item.area.left, item.area.top, item.area.right, item.area.bottom},
        item.is_secure,
        item.is_focused,
        item.is_enabled,
    };
    on_item(context, &given);
}

class Walk {
  public:
    Walk(int32_t milliseconds, int32_t most, void *context, OnItem on_item)
        : deadline(GetTickCount64() + milliseconds), most(most), context(context), on_item(on_item) {}

    bool is_cut = false;

    void read(HWND window) {
        if (std::find(seen.begin(), seen.end(), window) != seen.end()) return;
        Node root;
        RECT area = {};
        GetWindowRect(window, &area);
        if (SUCCEEDED(automation->ElementFromHandleBuildCache(window, whole.Get(), &root)) && root)
            walk(root.Get(), area, false);
        else
            is_cut = true;
    }

  private:
    ULONGLONG deadline;
    int32_t most;
    void *context;
    OnItem on_item;
    int visited = 0;
    std::vector<HWND> seen;

    void walk(IUIAutomationElement *node, const RECT &visible, bool is_inside) {
        if (++visited > most_nodes || (int32_t)kept.size() >= most || GetTickCount64() > deadline) {
            is_cut = true;
            return;
        }
        UIA_HWND window = nullptr;
        if (SUCCEEDED(node->get_CachedNativeWindowHandle(&window)) && window) {
            if (std::find(seen.begin(), seen.end(), (HWND)window) != seen.end()) return;
            seen.push_back((HWND)window);
        }
        RECT area = {}, shared;
        node->get_CachedBoundingRectangle(&area);
        if (!IsRectEmpty(&area) && !IntersectRect(&shared, &area, &visible)) return;
        std::string role = role_of(node);
        if (!role.empty() && !IsRectEmpty(&area) && !flag(node, UIA_IsOffscreenPropertyId, false)) {
            Item item = describe(node);
            bool is_plain = role == "text" || role == "image";
            if (!is_plain || (!is_inside && !item.label.empty())) {
                kept.push_back(node);
                hand_over(item, context, on_item);
            }
        }
        is_inside = is_inside || holds_words(role);
        for (Node &child : children(node)) walk(child.Get(), visible, is_inside);
    }
};

static bool is_popup_of(HWND window, DWORD process) {
    wchar_t kind[64] = L"";
    GetClassNameW(window, kind, 64);
    return window_process(window) == process && is_shown(window) && wcsstr(kind, L"tooltips") == nullptr;
}

bool screen_read(int32_t milliseconds, int32_t most, void *context, OnItem on_item) {
    std::lock_guard<std::mutex> hold(guard);
    kept.clear();
    HWND front = main_window();
    if (!automation || !front) return false;
    DWORD process = window_process(front);
    std::vector<HWND> above;
    each_window([&](HWND window) {
        if (window == front) return false;
        if (is_popup_of(window, process)) above.push_back(window);
        return true;
    });
    Walk walk(milliseconds, most, context, on_item);
    for (HWND window : above) walk.read(window);
    walk.read(front);
    return walk.is_cut;
}

static Node fresh(int32_t index) {
    Node node;
    if (index >= 0 && index < (int32_t)kept.size()) kept[index]->BuildUpdatedCache(whole.Get(), &node);
    return node;
}

bool screen_item(int32_t index, void *context, OnItem on_item) {
    std::lock_guard<std::mutex> hold(guard);
    Node node = fresh(index);
    if (!node) return false;
    hand_over(describe(node.Get()), context, on_item);
    return true;
}

bool screen_focused(void *context, OnItem on_item) {
    Node node;
    if (!automation || FAILED(automation->GetFocusedElementBuildCache(single.Get(), &node)) || !node) return false;
    int process = 0;
    node->get_CurrentProcessId(&process);
    if ((DWORD)process == GetCurrentProcessId()) return false;
    hand_over(describe(node.Get()), context, on_item);
    return true;
}

int32_t screen_field(uint64_t *mark) {
    Node node;
    if (!automation || FAILED(automation->GetFocusedElementBuildCache(single.Get(), &node)) || !node) return -1;
    bool has_value = flag(node.Get(), UIA_IsValuePatternAvailablePropertyId, false);
    bool is_read_only = flag(node.Get(), UIA_ValueIsReadOnlyPropertyId, true);
    if (!has_value || is_read_only || flag(node.Get(), UIA_IsPasswordPropertyId, false)) return -1;
    VARIANT value;
    VariantInit(&value);
    int32_t length = -1;
    if (SUCCEEDED(node->GetCachedPropertyValue(UIA_ValueValuePropertyId, &value)) && value.vt == VT_BSTR) {
        std::wstring_view held(value.bstrVal ? value.bstrVal : L"", SysStringLen(value.bstrVal));
        length = (int32_t)held.size();
        *mark = std::hash<std::wstring_view>()(held);
    }
    VariantClear(&value);
    return length;
}

bool screen_at(int32_t x, int32_t y, void *context, OnItem on_item) {
    Node node, first;
    ComPtr<IUIAutomationTreeWalker> walker;
    if (!automation || FAILED(automation->ElementFromPointBuildCache({x, y}, whole.Get(), &node)) || !node) return false;
    automation->get_ControlViewWalker(&walker);
    first = node;
    for (int step = 0; step < 4 && node; step++) {
        std::string role = role_of(node.Get());
        if (role == "button" || role == "link" || role == "menuitem" || role == "checkbox") {
            first = node;
            break;
        }
        Node parent;
        walker->GetParentElementBuildCache(node.Get(), whole.Get(), &parent);
        node = parent;
    }
    hand_over(describe(first.Get()), context, on_item);
    return true;
}

bool screen_press(int32_t index) {
    std::lock_guard<std::mutex> hold(guard);
    ComPtr<IUIAutomationInvokePattern> pattern;
    if (index < 0 || index >= (int32_t)kept.size()) return false;
    kept[index]->GetCurrentPatternAs(UIA_InvokePatternId, IID_PPV_ARGS(&pattern));
    return pattern && SUCCEEDED(pattern->Invoke());
}

void screen_reveal(int32_t index) {
    std::lock_guard<std::mutex> hold(guard);
    ComPtr<IUIAutomationScrollItemPattern> pattern;
    if (index < 0 || index >= (int32_t)kept.size()) return;
    kept[index]->GetCurrentPatternAs(UIA_ScrollItemPatternId, IID_PPV_ARGS(&pattern));
    if (pattern) pattern->ScrollIntoView();
}

static DWORD integrity(DWORD process) {
    HANDLE handle = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, process), token = nullptr;
    DWORD level = SECURITY_MANDATORY_SYSTEM_RID, size = 0;
    char data[256];
    if (handle && OpenProcessToken(handle, TOKEN_QUERY, &token) &&
        GetTokenInformation(token, TokenIntegrityLevel, data, sizeof data, &size)) {
        PSID id = ((TOKEN_MANDATORY_LABEL *)data)->Label.Sid;
        level = *GetSidSubAuthority(id, *GetSidSubAuthorityCount(id) - 1);
    }
    if (token) CloseHandle(token);
    if (handle) CloseHandle(handle);
    return level;
}

bool screen_front(FrontWindow *front) {
    HWND window = main_window();
    if (!window) return false;
    *front = {};
    front->process = window_process(window);
    std::wstring path = process_path(front->process);
    std::wstring exe = path.substr(path.find_last_of(L'\\') + 1);
    CharLowerBuffW(exe.data(), (DWORD)exe.size());
    strncpy_s(front->app, narrow(process_name(path)).c_str(), _TRUNCATE);
    strncpy_s(front->exe, narrow(exe).c_str(), _TRUNCATE);
    strncpy_s(front->title, narrow(window_title(window)).c_str(), _TRUNCATE);
    RECT area = {};
    GetWindowRect(window, &area);
    front->area = {area.left, area.top, area.right, area.bottom};
    static const DWORD own = integrity(GetCurrentProcessId());
    front->is_out_of_reach = integrity(front->process) > own;
    return true;
}
