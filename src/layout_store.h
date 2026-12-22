#ifndef LAYOUT_STORE_H
#define LAYOUT_STORE_H

#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>

bool layout_store_save(uint64_t sid, const char *name_or_path, char *out_path, size_t out_path_size, char *err_msg, size_t err_size);
bool layout_store_dump(uint64_t sid, FILE *rsp, char *err_msg, size_t err_size);
bool layout_store_restore(uint64_t sid, const char *name_or_path, char *out_path, size_t out_path_size, char *err_msg, size_t err_size);

bool layout_store_save_session(const char *name_or_path, char *out_path, size_t out_path_size, char *err_msg, size_t err_size);
bool layout_store_dump_session(FILE *rsp, char *err_msg, size_t err_size);
bool layout_store_restore_session(const char *name_or_path, char *out_path, size_t out_path_size, char *err_msg, size_t err_size);

//
// NOTE: the places of windows (struct window_place) are kept in a file, so that they are still known after a restart of the
// service. The windows are the same ones then, and are recognized by their id. That does not hold after a restart of macOS,
// which is what sessions are for.
//
struct window;
void layout_store_load_places(void);
void layout_store_apply_place(struct window *window);
void layout_store_schedule_places(void);
void layout_store_save_places(void);

#endif
