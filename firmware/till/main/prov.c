// SPDX-License-Identifier: AGPL-3.0-or-later
#include "prov.h"
#include "sdkconfig.h"

#if CONFIG_SOC_WIFI_SUPPORTED

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "cfg.h"
#include "esp_event.h"
#include "esp_netif.h"
#include "esp_srp.h"
#include "esp_system.h"
#include "esp_wifi.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "prov_setup.h"
#include "trace.h"
#include "wifi_provisioning/manager.h"
#include "wifi_provisioning/scheme_softap.h"

static void (*s_on_state)(prov_state_t);
static prov_setup_t s_setup;
static bool s_have_setup;
static wifi_net_t s_net;
static char *s_salt, *s_verifier;

static void tell(prov_state_t st) { if (s_on_state) s_on_state(st); }

static esp_err_t setup_handler(uint32_t session, const uint8_t *in, ssize_t inlen, uint8_t **out, ssize_t *outlen, void *priv) {
    prov_setup_t got;
    ps_verdict_t v = in && inlen > 0 ? prov_setup_parse((const char *)in, (size_t)inlen, &got) : PS_UNREADABLE;
    if (v == PS_OK) { s_setup = got; s_have_setup = true; }
    trace("setup link: the installation %s", ps_reason(v));
    if (v != PS_OK) tell(PROV_REFUSED);
    const char *answer = ps_reason(v);
    *out = (uint8_t *)strdup(answer);
    if (!*out) return ESP_ERR_NO_MEM;
    *outlen = (ssize_t)strlen(answer) + 1;
    return ESP_OK;
}

static void restart_task(void *arg) {
    vTaskDelay(pdMS_TO_TICKS(3000));   // the app reads the last answer before the access point closes
    esp_restart();
}

static void on_event(void *arg, esp_event_base_t base, int32_t id, void *data) {
    if (base != WIFI_PROV_EVENT) return;
    switch (id) {
    case WIFI_PROV_CRED_RECV: {
        const wifi_sta_config_t *c = data;
        memset(&s_net, 0, sizeof s_net);
        snprintf(s_net.ssid, sizeof s_net.ssid, "%.*s", (int)sizeof c->ssid, (const char *)c->ssid);
        snprintf(s_net.pass, sizeof s_net.pass, "%.*s", (int)sizeof c->password, (const char *)c->password);
        trace("setup link: a network to join");   // never its name or password
        tell(PROV_JOINING);
        break;
    }
    case WIFI_PROV_CRED_FAIL:
        trace("setup link: the network could not be joined");
        tell(PROV_JOIN_FAILED);
        wifi_prov_mgr_reset_sm_state_on_failure();   // the app may hand another one
        break;
    case WIFI_PROV_CRED_SUCCESS:
        if (!s_have_setup) {
            // a network without the installation: nothing is kept; the board offers a new link after the restart
            trace("setup link: joined, but no installation was handed over");
            tell(PROV_REFUSED);
            break;
        }
        if (cfg_save_setup(&s_net, s_setup.url, s_setup.anon, s_setup.lang, s_setup.code) != ESP_OK) {
            trace("setup link: the setup could not be kept");
            tell(PROV_REFUSED);
            break;
        }
        trace("setup link: set up");
        tell(PROV_DONE);
        break;
    case WIFI_PROV_END:
        memset(&s_net, 0, sizeof s_net);
        free(s_salt); free(s_verifier); s_salt = s_verifier = NULL;
        wifi_prov_mgr_deinit();
        // set up, the board starts on its network; else it starts again with a new link and a new proof
        xTaskCreate(restart_task, "restart", 2048, NULL, 5, NULL);
        break;
    default: break;
    }
}

esp_err_t prov_start(const char *service, const char *pop, void (*on_state)(prov_state_t s)) {
    s_on_state = on_state;
    ESP_ERROR_CHECK(esp_netif_init());
    ESP_ERROR_CHECK(esp_event_loop_create_default());
    esp_netif_create_default_wifi_sta();
    esp_netif_create_default_wifi_ap();
    wifi_init_config_t init = WIFI_INIT_CONFIG_DEFAULT();
    ESP_ERROR_CHECK(esp_wifi_init(&init));
    ESP_ERROR_CHECK(esp_event_handler_register(WIFI_PROV_EVENT, ESP_EVENT_ANY_ID, on_event, NULL));
    wifi_prov_mgr_config_t c = {.scheme = wifi_prov_scheme_softap, .scheme_event_handler = WIFI_PROV_EVENT_HANDLER_NONE};
    esp_err_t e = wifi_prov_mgr_init(c);
    if (e != ESP_OK) return e;
    int vlen = 0;
    e = esp_srp_gen_salt_verifier("wifiprov", strlen("wifiprov"), pop, strlen(pop), &s_salt, 16, &s_verifier, &vlen);
    if (e != ESP_OK) { wifi_prov_mgr_deinit(); return e; }
    static wifi_prov_security2_params_t sec;
    sec = (wifi_prov_security2_params_t){.salt = s_salt, .salt_len = 16, .verifier = s_verifier, .verifier_len = (uint16_t)vlen};
    wifi_prov_mgr_endpoint_create(PROV_SETUP_ENDPOINT);
    // an open access point: the session itself is secured by Security 2 with the proof from the QR
    e = wifi_prov_mgr_start_provisioning(WIFI_PROV_SECURITY_2, &sec, service, NULL);
    if (e != ESP_OK) { wifi_prov_mgr_deinit(); return e; }
    e = wifi_prov_mgr_endpoint_register(PROV_SETUP_ENDPOINT, setup_handler, NULL);
    if (e == ESP_OK) { trace("setup link open: %s", service); tell(PROV_OPEN); }
    return e;
}

bool prov_available(void) { return true; }

#else
// #4466 -- a board whose Wi-Fi is a companion chip (the CrowPanel P4's ESP32-C6 through esp_hosted) has no local
// provisioning in this ESP-IDF: it offers no setup link and its QR names no proof (slice 2 measures Bluetooth there)
bool prov_available(void) { return false; }
esp_err_t prov_start(const char *service, const char *pop, void (*on_state)(prov_state_t s)) { return ESP_ERR_NOT_SUPPORTED; }
#endif
