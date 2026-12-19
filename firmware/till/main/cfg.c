// SPDX-License-Identifier: AGPL-3.0-or-later
#include "cfg.h"
#include <stdlib.h>
#include <string.h>
#include "nvs.h"
#include "nvs_flash.h"
#include "server_url.h"

cfg_t g_cfg;
#define NS "deskilo"

static void get(nvs_handle_t h, const char *key, char *out, size_t cap) {
    size_t n = cap;
    if (nvs_get_str(h, key, out, &n) != ESP_OK) out[0] = 0;
}

esp_err_t cfg_load(void) {
    esp_err_t e = nvs_flash_init();
    if (e == ESP_ERR_NVS_NO_FREE_PAGES || e == ESP_ERR_NVS_NEW_VERSION_FOUND) { nvs_flash_erase(); e = nvs_flash_init(); }
    if (e != ESP_OK) return e;
    memset(&g_cfg, 0, sizeof g_cfg);
    nvs_handle_t h;
    if (nvs_open(NS, NVS_READONLY, &h) != ESP_OK) return ESP_OK;
    get(h, "role", g_cfg.role, sizeof g_cfg.role);
    // #4466 -- the first network keeps the keys of a board provisioned before there were three
    static const char *const keys[WIFI_NETS][2] = {{"ssid", "wifi_pass"}, {"ssid2", "wifi_pass2"}, {"ssid3", "wifi_pass3"}};
    wifi_net_t read[WIFI_NETS];
    for (int i = 0; i < WIFI_NETS; i++) {
        get(h, keys[i][0], read[i].ssid, sizeof read[i].ssid);
        get(h, keys[i][1], read[i].pass, sizeof read[i].pass);
    }
    g_cfg.n_nets = wifi_nets_known(read, g_cfg.nets);
    memset(read, 0, sizeof read);
    get(h, "url", g_cfg.url, sizeof g_cfg.url);
    get(h, "anon", g_cfg.anon, sizeof g_cfg.anon);
    get(h, "ws_name", g_cfg.workspace_name, sizeof g_cfg.workspace_name);
    get(h, "lang", g_cfg.lang, sizeof g_cfg.lang);
    // the revision of these settings, written by the app beside them: said in the board's hello once it is ready
    char rev[12];
    get(h, "rev", rev, sizeof rev);
    g_cfg.rev = (int)strtol(rev, NULL, 10);
    nvs_close(h);
    return ESP_OK;
}

bool cfg_complete(void) {
    // #4474: a server address the board would not send to (server_url.h) leaves the board unset, never half-working
    // #4906: a board on a USB link has no Wi-Fi network to know
#if CONFIG_DESKILO_NET_USB_LINK
    const bool reachable = true;
#else
    const bool reachable = g_cfg.n_nets > 0;
#endif
    return reachable && server_url_ok(g_cfg.url, sizeof g_cfg.url) && g_cfg.anon[0] &&
           (strcmp(g_cfg.role, "till") == 0 || strcmp(g_cfg.role, "roll") == 0 || strcmp(g_cfg.role, "tag") == 0 ||
            strcmp(g_cfg.role, "seat") == 0 || strcmp(g_cfg.role, "auto") == 0);
}


bool cfg_tall(void) {
    nvs_handle_t h;
    uint8_t v = 0;
    if (nvs_open(NS, NVS_READONLY, &h) != ESP_OK) return false;
    if (nvs_get_u8(h, "tall", &v) != ESP_OK) v = 0;
    nvs_close(h);
    return v == 1;
}

esp_err_t cfg_set_tall(bool tall) {
    nvs_handle_t h;
    esp_err_t e = nvs_open(NS, NVS_READWRITE, &h);
    if (e != ESP_OK) return e;
    e = nvs_set_u8(h, "tall", tall ? 1 : 0);
    if (e == ESP_OK) e = nvs_commit(h);
    nvs_close(h);
    return e;
}

void cfg_chosen_use(char *out, int cap) {
    nvs_handle_t h;
    out[0] = 0;
    if (nvs_open(NS, NVS_READONLY, &h) != ESP_OK) return;
    get(h, "use", out, (size_t)cap);
    nvs_close(h);
}

esp_err_t cfg_set_chosen_use(const char *use) {
    nvs_handle_t h;
    esp_err_t e = nvs_open(NS, NVS_READWRITE, &h);
    if (e != ESP_OK) return e;
    e = nvs_set_str(h, "use", use);
    if (e == ESP_OK) e = nvs_commit(h);
    nvs_close(h);
    return e;
}

esp_err_t cfg_erase(void) {
    nvs_handle_t h;
    esp_err_t e = nvs_open(NS, NVS_READWRITE, &h);
    if (e != ESP_OK) return e;
    e = nvs_erase_all(h);
    if (e == ESP_OK) e = nvs_commit(h);
    nvs_close(h);
    memset(&g_cfg, 0, sizeof g_cfg);
    return e;
}

esp_err_t cfg_save_setup(const wifi_net_t *net, const char *url, const char *anon, const char *lang, const char *code) {
    nvs_handle_t h;
    esp_err_t e = nvs_open(NS, NVS_READWRITE, &h);
    if (e != ESP_OK) return e;
    const char *pairs[][2] = {{"ssid", net->ssid}, {"wifi_pass", net->pass}, {"url", url}, {"anon", anon},
                              {"role", "auto"}, {"setup_code", code}};
    for (unsigned i = 0; i < sizeof pairs / sizeof *pairs && e == ESP_OK; i++) e = nvs_set_str(h, pairs[i][0], pairs[i][1]);
    if (e == ESP_OK && lang && lang[0]) e = nvs_set_str(h, "lang", lang);
    if (e == ESP_OK) e = nvs_commit(h);
    nvs_close(h);
    return e;
}

bool cfg_setup_code(char *out, int cap) {
    nvs_handle_t h;
    out[0] = 0;
    if (nvs_open(NS, NVS_READONLY, &h) != ESP_OK) return false;
    get(h, "setup_code", out, (size_t)cap);
    nvs_close(h);
    return out[0] != 0;
}

void cfg_forget_setup_code(void) {
    nvs_handle_t h;
    if (nvs_open(NS, NVS_READWRITE, &h) != ESP_OK) return;
    nvs_erase_key(h, "setup_code");
    nvs_commit(h);
    nvs_close(h);
}
