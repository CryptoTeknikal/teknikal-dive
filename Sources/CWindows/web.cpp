#include <windows.h>

#include <winhttp.h>

#include <algorithm>
#include <memory>
#include <string>

#include "cwindows.h"
#include "text.h"

#pragma comment(lib, "winhttp.lib")

struct Closer {
    void operator()(void *handle) const { WinHttpCloseHandle(handle); }
};
using Handle = std::unique_ptr<void, Closer>;

static const wchar_t *problem() {
    switch (GetLastError()) {
        case ERROR_WINHTTP_TIMEOUT: return L"did not answer in time";
        case ERROR_WINHTTP_NAME_NOT_RESOLVED: return L"was not found: is the internet on?";
        case ERROR_WINHTTP_SECURE_FAILURE: return L"has no safe connection";
        default: return L"could not be reached";
    }
}

static HINTERNET browser() {
    static HINTERNET made = WinHttpOpen(
        L"teknikal-dive", WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY, WINHTTP_NO_PROXY_NAME, WINHTTP_NO_PROXY_BYPASS, 0);
    return made;
}

static bool write(HINTERNET request, const char *body, int32_t size) {
    for (int32_t sent = 0; sent < size;) {
        DWORD count = 0, wanted = (DWORD)std::min(size - sent, 1 << 16);
        if (!WinHttpWriteData(request, body + sent, wanted, &count) || !count) return false;
        sent += (int32_t)count;
    }
    return true;
}

static bool read(HINTERNET request, std::string &answer) {
    char part[1 << 16];
    for (DWORD count = 1; count;) {
        if (!WinHttpReadData(request, part, sizeof part, &count)) return false;
        answer.append(part, count);
    }
    return true;
}

void web_fetch(
    const char *method, const char *address, const char *headers, const void *body, int32_t size, int32_t milliseconds,
    void *context, OnAnswer on_answer) {
    std::wstring url = wide(address), lines = wide(headers);
    URL_COMPONENTSW parts = {sizeof parts};
    parts.dwHostNameLength = parts.dwUrlPathLength = parts.dwExtraInfoLength = (DWORD)-1;
    bool is_address = WinHttpCrackUrl(url.c_str(), 0, 0, &parts);
    std::wstring host(is_address ? parts.lpszHostName : L"That address", is_address ? parts.dwHostNameLength : 12);
    auto fail = [&] { on_answer(context, 0, nullptr, 0, narrow(host + L" " + problem()).c_str()); };
    if (!is_address || !browser()) return fail();
    std::wstring path(parts.lpszUrlPath, parts.dwUrlPathLength + parts.dwExtraInfoLength);
    Handle site(WinHttpConnect(browser(), host.c_str(), parts.nPort, 0));
    if (!site) return fail();
    DWORD safety = parts.nScheme == INTERNET_SCHEME_HTTPS ? WINHTTP_FLAG_SECURE : 0;
    Handle request(WinHttpOpenRequest(
        site.get(), wide(method).c_str(), path.c_str(), nullptr, WINHTTP_NO_REFERER, WINHTTP_DEFAULT_ACCEPT_TYPES, safety));
    if (!request) return fail();
    DWORD unwanted = WINHTTP_DISABLE_COOKIES;
    WinHttpSetOption(request.get(), WINHTTP_OPTION_DISABLE_FEATURE, &unwanted, sizeof unwanted);
    WinHttpSetTimeouts(request.get(), milliseconds, milliseconds, milliseconds, milliseconds);
    DWORD status = 0, length = sizeof status;
    std::string answer;
    bool is_answered =
        WinHttpSendRequest(request.get(), lines.c_str(), (DWORD)-1, WINHTTP_NO_REQUEST_DATA, 0, (DWORD)size, 0) &&
        write(request.get(), (const char *)body, size) && WinHttpReceiveResponse(request.get(), nullptr) &&
        WinHttpQueryHeaders(
            request.get(), WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER, WINHTTP_HEADER_NAME_BY_INDEX, &status,
            &length, WINHTTP_NO_HEADER_INDEX) &&
        read(request.get(), answer);
    if (!is_answered) return fail();
    on_answer(context, (int32_t)status, answer.data(), (int32_t)answer.size(), nullptr);
}
