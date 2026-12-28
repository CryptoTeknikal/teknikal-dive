#pragma once
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

int64_t link_listen(const char *path);
int64_t link_accept(int64_t listener);
int64_t link_connect(const char *path);
int32_t link_read(int64_t link, void *into, int32_t size);
int32_t link_write(int64_t link, const void *from, int32_t size);
void link_shut(int64_t link);
void link_close(int64_t link);

int32_t open_nowhere(void);

#ifdef __cplusplus
}
#endif
