#pragma once
#include <windows.h>

#include <functional>
#include <string>

void each_window(const std::function<bool(HWND)> &visit);
DWORD window_process(HWND window);
std::wstring window_title(HWND window);
std::wstring process_path(DWORD process);
std::wstring process_name(const std::wstring &path);
bool is_shown(HWND window);
HWND front_window();
HWND main_window();
