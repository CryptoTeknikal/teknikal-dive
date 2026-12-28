#include <windows.h>

#include <fstream>
#include <string>

static std::wstring own_path() {
    wchar_t path[MAX_PATH];
    GetModuleFileNameW(nullptr, path, MAX_PATH);
    return path;
}

static std::wstring given_arguments() {
    const wchar_t *line = GetCommandLineW();
    bool quoted = false;
    while (*line && (quoted || *line != L' ')) quoted ^= *line++ == L'"';
    return line;
}

int main() {
    std::wstring script = own_path();
    script.resize(script.rfind(L'.'));
    std::string first;
    std::ifstream file(script.c_str());
    std::getline(file, first);
    bool is_bash = first.find("bash") != std::string::npos;
    std::wstring line = is_bash ? L"\"C:\\Program Files\\Git\\bin\\bash.exe\"" : L"python.exe";
    line += L" \"" + script + L"\"" + given_arguments();

    HANDLE job = CreateJobObjectW(nullptr, nullptr);
    JOBOBJECT_EXTENDED_LIMIT_INFORMATION limits = {};
    limits.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
    SetInformationJobObject(job, JobObjectExtendedLimitInformation, &limits, sizeof limits);
    AssignProcessToJobObject(job, GetCurrentProcess());

    STARTUPINFOW start = {sizeof start};
    start.dwFlags = STARTF_USESTDHANDLES;
    start.hStdInput = GetStdHandle(STD_INPUT_HANDLE);
    start.hStdOutput = GetStdHandle(STD_OUTPUT_HANDLE);
    start.hStdError = GetStdHandle(STD_ERROR_HANDLE);
    PROCESS_INFORMATION child;
    if (!CreateProcessW(nullptr, line.data(), nullptr, nullptr, TRUE, 0, nullptr, nullptr, &start, &child)) return 127;
    WaitForSingleObject(child.hProcess, INFINITE);
    DWORD code = 1;
    GetExitCodeProcess(child.hProcess, &code);
    return (int)code;
}
