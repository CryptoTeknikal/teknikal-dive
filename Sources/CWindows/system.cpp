#include <windows.h>

#include <wincred.h>

#include <string>

#include "text.h"
#include "ui.h"

#pragma comment(lib, "advapi32.lib")

void quiet_console(void) {
    wchar_t line[] = L"cmd.exe /d /c pause";
    STARTUPINFOW start = {sizeof start};
    PROCESS_INFORMATION child;
    if (GetConsoleWindow()) return;
    if (!CreateProcessW(nullptr, line, nullptr, nullptr, FALSE, CREATE_NO_WINDOW, nullptr, nullptr, &start, &child)) return;
    for (int tries = 0; tries < 100 && !AttachConsole(child.dwProcessId); tries++) Sleep(10);
    TerminateProcess(child.hProcess, 0);
    CloseHandle(child.hThread);
    CloseHandle(child.hProcess);
}

bool secret_write(const char *name, const char *value) {
    std::wstring target = L"Teknikal Dive/" + wide(name);
    std::string secret = value;
    if (secret.empty()) return CredDeleteW(target.c_str(), CRED_TYPE_GENERIC, 0);
    CREDENTIALW kept = {};
    kept.Type = CRED_TYPE_GENERIC;
    kept.TargetName = target.data();
    kept.UserName = target.data();
    kept.CredentialBlob = (BYTE *)secret.data();
    kept.CredentialBlobSize = (DWORD)secret.size();
    kept.Persist = CRED_PERSIST_LOCAL_MACHINE;
    return CredWriteW(&kept, 0);
}

bool secret_read(const char *name, void *context, OnApp on_secret) {
    CREDENTIALW *kept = nullptr;
    if (!CredReadW((L"Teknikal Dive/" + wide(name)).c_str(), CRED_TYPE_GENERIC, 0, &kept)) return false;
    std::string value((const char *)kept->CredentialBlob, kept->CredentialBlobSize);
    CredFree(kept);
    on_secret(context, name, value.c_str());
    return true;
}
