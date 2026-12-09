// SPDX-License-Identifier: AGPL-3.0-or-later
// #4519 -- NVS for the host tests: a store in memory that outlives a handle, as flash outlives a restart, and counts writes.
#pragma once
#include <stddef.h>
#include <stdint.h>
#include "esp_err.h"

typedef int nvs_handle_t;
typedef enum { NVS_READONLY, NVS_READWRITE } nvs_open_mode_t;

esp_err_t nvs_open_from_partition(const char *part, const char *ns, nvs_open_mode_t mode, nvs_handle_t *h);
esp_err_t nvs_get_blob(nvs_handle_t h, const char *key, void *out, size_t *len);
esp_err_t nvs_set_blob(nvs_handle_t h, const char *key, const void *value, size_t len);
esp_err_t nvs_get_str(nvs_handle_t h, const char *key, char *out, size_t *len);
esp_err_t nvs_set_str(nvs_handle_t h, const char *key, const char *value);
esp_err_t nvs_get_u8(nvs_handle_t h, const char *key, uint8_t *out);
esp_err_t nvs_set_u8(nvs_handle_t h, const char *key, uint8_t value);
esp_err_t nvs_erase_key(nvs_handle_t h, const char *key);
esp_err_t nvs_erase_all(nvs_handle_t h);
esp_err_t nvs_open(const char *ns, nvs_open_mode_t mode, nvs_handle_t *h);
esp_err_t nvs_commit(nvs_handle_t h);
void nvs_close(nvs_handle_t h);

// One store for every namespace and partition: the tests name distinct keys.
// The test's view: how many values were written, whether any written value holds [text], and a wiped flash.
int nvs_host_writes(void);
int nvs_host_holds(const char *text);
void nvs_host_erase(void);
