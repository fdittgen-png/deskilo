// SPDX-License-Identifier: AGPL-3.0-or-later
#include "nvs.h"
#include <stdio.h>
#include <string.h>

#define SLOTS 16
static struct { char key[32]; unsigned char v[128]; size_t n; int used; } s_kv[SLOTS];
static int s_writes;

static int find(const char *key) {
    for (int i = 0; i < SLOTS; i++) if (s_kv[i].used && !strcmp(s_kv[i].key, key)) return i;
    return -1;
}
static esp_err_t put(const char *key, const void *v, size_t n) {
    int i = find(key);
    for (int j = 0; i < 0 && j < SLOTS; j++) if (!s_kv[j].used) i = j;
    if (i < 0 || n > sizeof s_kv[i].v) return ESP_FAIL;
    snprintf(s_kv[i].key, sizeof s_kv[i].key, "%s", key);
    memcpy(s_kv[i].v, v, n);
    s_kv[i].n = n;
    s_kv[i].used = 1;
    s_writes++;
    return ESP_OK;
}
esp_err_t nvs_open_from_partition(const char *part, const char *ns, nvs_open_mode_t mode, nvs_handle_t *h) { *h = 1; return ESP_OK; }
esp_err_t nvs_get_blob(nvs_handle_t h, const char *key, void *out, size_t *len) {
    int i = find(key);
    if (i < 0) return ESP_ERR_NVS_NOT_FOUND;
    if (*len < s_kv[i].n) return ESP_ERR_INVALID_SIZE;
    memcpy(out, s_kv[i].v, s_kv[i].n);
    *len = s_kv[i].n;
    return ESP_OK;
}
esp_err_t nvs_set_blob(nvs_handle_t h, const char *key, const void *value, size_t len) { return put(key, value, len); }
esp_err_t nvs_get_str(nvs_handle_t h, const char *key, char *out, size_t *len) {
    int i = find(key);
    if (i < 0) return ESP_ERR_NVS_NOT_FOUND;
    if (*len < s_kv[i].n) return ESP_ERR_INVALID_SIZE;
    memcpy(out, s_kv[i].v, s_kv[i].n);
    *len = s_kv[i].n;
    return ESP_OK;
}
esp_err_t nvs_set_str(nvs_handle_t h, const char *key, const char *value) { return put(key, value, strlen(value) + 1); }
esp_err_t nvs_get_u8(nvs_handle_t h, const char *key, uint8_t *out) {
    size_t n = 1;
    return nvs_get_blob(h, key, out, &n);
}
esp_err_t nvs_set_u8(nvs_handle_t h, const char *key, uint8_t value) { return put(key, &value, 1); }
esp_err_t nvs_erase_key(nvs_handle_t h, const char *key) {
    int i = find(key);
    if (i < 0) return ESP_ERR_NVS_NOT_FOUND;
    memset(&s_kv[i], 0, sizeof s_kv[i]);
    return ESP_OK;
}
esp_err_t nvs_erase_all(nvs_handle_t h) { nvs_host_erase(); return ESP_OK; }
esp_err_t nvs_open(const char *ns, nvs_open_mode_t mode, nvs_handle_t *h) { *h = 1; return ESP_OK; }
esp_err_t nvs_commit(nvs_handle_t h) { return ESP_OK; }
void nvs_close(nvs_handle_t h) {}
int nvs_host_writes(void) { return s_writes; }
int nvs_host_holds(const char *text) {
    size_t t = strlen(text);
    for (int i = 0; i < SLOTS; i++)
        for (size_t k = 0; s_kv[i].used && k + t <= s_kv[i].n; k++)
            if (!memcmp(s_kv[i].v + k, text, t)) return 1;
    return 0;
}
void nvs_host_erase(void) { memset(s_kv, 0, sizeof s_kv); }
