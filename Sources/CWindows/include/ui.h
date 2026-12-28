#pragma once
#include <stdbool.h>
#include <stdint.h>

#include "cwindows.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef enum { UI_BAR, UI_SETTINGS } UiPage;

typedef void (*OnMessage)(const char *json);
typedef void (*OnArea)(void *context, Area area);

bool ui_start(const char *pages, const char *data, const char *title, OnMessage on_message);
void ui_post(UiPage page, const char *json);
void ui_place_bar(Area area);
void ui_show_bar(bool is_shown);
void ui_open_settings(void);
void ui_work_areas(void *context, OnArea on_area);
void ui_set_tray(bool is_listening);
bool ui_use_hotkey(uint32_t modifiers, uint16_t code);
void ui_step_aside(bool is_aside);
void ui_leave_picture(bool is_left);
void ui_take_keys(void);
void ui_give_keys_back(void);
bool ui_is_only(void);
void ui_stop(void);
void ui_say(const char *title, const char *text);

void pointer_start(void);
void pointer_say(const char *text, double scale);
void pointer_glide(int32_t x, int32_t y, double seconds);
void pointer_where(int32_t *x, int32_t *y);
void pointer_mark(Area area);
void pointer_unmark(void);
void pointer_press(void);
void pointer_leave(void);
void pointer_leave_picture(bool is_left);

void quiet_console(void);
bool watch_user(OnMessage on_message);

bool secret_write(const char *name, const char *value);
bool secret_read(const char *name, void *context, OnApp on_secret);

#ifdef __cplusplus
}
#endif
