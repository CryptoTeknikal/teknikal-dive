#pragma once
#include <windows.h>

#include <string>

inline std::string narrow(const wchar_t *text, int length) {
    int size = WideCharToMultiByte(CP_UTF8, 0, text, length, nullptr, 0, nullptr, nullptr);
    std::string made(size, 0);
    WideCharToMultiByte(CP_UTF8, 0, text, length, made.data(), size, nullptr, nullptr);
    return made;
}

inline std::string narrow(const std::wstring &text) { return narrow(text.data(), (int)text.size()); }

inline std::wstring wide(const std::string &text) {
    int size = MultiByteToWideChar(CP_UTF8, 0, text.data(), (int)text.size(), nullptr, 0);
    std::wstring made(size, 0);
    MultiByteToWideChar(CP_UTF8, 0, text.data(), (int)text.size(), made.data(), size);
    return made;
}
