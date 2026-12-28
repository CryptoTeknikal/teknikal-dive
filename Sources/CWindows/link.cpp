#include "cwindows.h"

#include <winsock2.h>

#include <afunix.h>
#include <string.h>

#pragma comment(lib, "ws2_32.lib")

static SOCKET make(const char *path, sockaddr_un *address) {
    WSADATA data;
    if (WSAStartup(MAKEWORD(2, 2), &data)) return INVALID_SOCKET;
    *address = {};
    address->sun_family = AF_UNIX;
    if (strcpy_s(address->sun_path, path)) return INVALID_SOCKET;
    return socket(AF_UNIX, SOCK_STREAM, 0);
}

int64_t link_listen(const char *path) {
    if (strlen(path) >= UNIX_PATH_MAX) return -1;
    sockaddr_un address;
    SOCKET made = make(path, &address);
    if (made == INVALID_SOCKET) return -1;
    if (bind(made, (sockaddr *)&address, sizeof address) == 0 && listen(made, 1) == 0) return (int64_t)made;
    closesocket(made);
    return -1;
}

int64_t link_accept(int64_t listener) {
    SOCKET made = accept((SOCKET)listener, nullptr, nullptr);
    return made == INVALID_SOCKET ? -1 : (int64_t)made;
}

int64_t link_connect(const char *path) {
    if (strlen(path) >= UNIX_PATH_MAX) return -1;
    sockaddr_un address;
    SOCKET made = make(path, &address);
    if (made == INVALID_SOCKET) return -1;
    if (connect(made, (sockaddr *)&address, sizeof address) == 0) return (int64_t)made;
    closesocket(made);
    return -1;
}

int32_t link_read(int64_t link, void *into, int32_t size) { return recv((SOCKET)link, (char *)into, size, 0); }

int32_t link_write(int64_t link, const void *from, int32_t size) {
    return send((SOCKET)link, (const char *)from, size, 0);
}

void link_shut(int64_t link) { shutdown((SOCKET)link, SD_BOTH); }

void link_close(int64_t link) { closesocket((SOCKET)link); }
