#pragma once
#include <stdbool.h>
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

typedef void (*OnAnswer)(void *context, int32_t status, const void *data, int32_t size, const char *problem);
void web_fetch(
    const char *method, const char *address, const char *headers, const void *body, int32_t size, int32_t milliseconds,
    void *context, OnAnswer on_answer);

typedef struct {
    int32_t left, top, right, bottom;
} Area;

typedef struct {
    char app[256];
    char exe[260];
    char title[1024];
    Area area;
    uint32_t process;
    bool is_out_of_reach;
} FrontWindow;

typedef struct {
    const char *role;
    const char *label;
    const char *value;
    Area area;
    bool is_secure, is_focused, is_enabled;
} ScreenItem;

typedef void (*OnItem)(void *context, const ScreenItem *item);
typedef void (*OnPicture)(void *context, const void *jpeg, int32_t size, int32_t width, int32_t height, Area area);
typedef void (*OnText)(void *context, const uint16_t *units, int32_t count);
typedef void (*OnApp)(void *context, const char *name, const char *id);

void screen_begin(void);
bool screen_front(FrontWindow *front);
bool screen_read(int32_t milliseconds, int32_t most, void *context, OnItem on_item);
bool screen_focused(void *context, OnItem on_item);
bool screen_field(void *context, OnText on_text);
bool screen_at(int32_t x, int32_t y, void *context, OnItem on_item);
bool screen_item(int32_t index, void *context, OnItem on_item);
bool screen_press(int32_t index);
void screen_reveal(int32_t index);
bool screen_picture(int32_t x, int32_t y, int32_t widest, void *context, OnPicture on_picture);

typedef enum { HAND_LEFT, HAND_RIGHT } HandButton;

typedef struct {
    uint16_t code;
    bool needs_shift;
} Stroke;

void hands_cursor(int32_t *x, int32_t *y);
void hands_put_cursor(int32_t x, int32_t y);
bool hands_move(int32_t x, int32_t y);
bool hands_button(HandButton button, bool is_down);
bool hands_wheel(int32_t notches);
bool hands_stroke(uint16_t unit, Stroke *stroke);
bool hands_write(const uint16_t *units, int32_t count);
bool hands_key(uint16_t code, bool is_down);
uint16_t hands_code(uint16_t character);

void apps_list(void *context, OnApp on_app);
void apps_running(void *context, OnApp on_app);
bool apps_start(const char *id);
bool apps_show(const char *id);
bool apps_is_front(const char *id);
bool apps_open(const char *address);

#ifdef __cplusplus
}
#endif

#include "ui.h"
