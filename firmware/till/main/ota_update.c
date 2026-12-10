// SPDX-License-Identifier: AGPL-3.0-or-later
#include "ota_update.h"

#include <stdio.h>
#include <string.h>
#include <time.h>

#include "board.h"
#include "boot_health.h"
#include "esp_app_desc.h"
#include "esp_crt_bundle.h"
#include "esp_http_client.h"
#include "esp_ota_ops.h"
#include "esp_system.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "nvs.h"
#include "sdkconfig.h"
#include "trace.h"
#include "update_download.h"
#include "update_manifest.h"
#include "update_trust.h"

// The server protocol major this board speaks (contracts/embedded_till/v1) and the schema of the records it keeps
#define TILL_PROTOCOL 1
#define TILL_JOURNAL_SCHEMA 0
#define NS "ota"
#define LOOK_EVERY_HOURS 6
#define HEALTH_EVERY_US (30 * 1000 * 1000)
#define MANIFEST_MAX 2048
#define SIG_MAX 128
#define DOWNLOAD_TRIES 3

static bool s_trial;                 // this image runs on trial: just updated, not yet accepted
static volatile bool s_answered;     // the server answered since the start
static boot_health_t s_health;
static esp_timer_handle_t s_health_timer;
static up_state_t s_state = UP_IDLE;

// --- the trial of a new image -------------------------------------------------------------------------------------

void ota_boot(void) {
    const esp_partition_t *running = esp_ota_get_running_partition();
    esp_ota_img_states_t st;
    s_trial = running && esp_ota_get_state_partition(running, &st) == ESP_OK && st == ESP_OTA_IMG_PENDING_VERIFY;
    if (s_trial) { s_state = UP_PENDING_HEALTH; trace("update: this image is on trial"); }
}

static void judge(void) {
    s_health.server_answered = s_answered;
    health_verdict_t v = boot_health(&s_health);
    if (v == HEALTH_WAIT) return;
    if (s_health_timer) esp_timer_stop(s_health_timer);
    if (v == HEALTH_ACCEPT) {
        esp_err_t e = esp_ota_mark_app_valid_cancel_rollback();
        s_trial = false;
        s_state = update_next(s_state, UE_HEALTHY, NULL, NULL);
        trace("update: this image is accepted (%s)", esp_err_to_name(e));
        return;
    }
    s_state = update_next(s_state, UE_UNHEALTHY, NULL, NULL);
    trace("update: this image failed its checks (records %d, display %d, input %d, server %d after %d): going back",
          s_health.records_readable, s_health.display_up, s_health.input_running, s_health.server_answered,
          s_health.attempts);
    esp_ota_mark_app_invalid_rollback_and_reboot();   // returns only when there is no image to go back to
    trace("update: no image to go back to");
}

static void health_tick(void *arg) {
    if (!s_trial) return;
    s_health.attempts++;
    judge();
}

void ota_local_checks(bool records_readable, bool display_up, bool input_running) {
    if (!s_trial) {
        // #4474: the screens are up, so this image works (a no-op for an image that was never on trial)
        esp_err_t valid = esp_ota_mark_app_valid_cancel_rollback();
        if (valid != ESP_OK) trace("this image could not be marked as working: %s", esp_err_to_name(valid));
        return;
    }
    s_health = (boot_health_t){.records_readable = records_readable, .display_up = display_up, .input_running = input_running};
    judge();
    if (!s_trial) return;
    const esp_timer_create_args_t t = {.callback = health_tick, .name = "ota_health"};
    if (esp_timer_create(&t, &s_health_timer) == ESP_OK) esp_timer_start_periodic(s_health_timer, HEALTH_EVERY_US);
}

void ota_server_answered(void) {
    if (s_answered) return;
    s_answered = true;
    if (s_trial) judge();
}

// --- looking for an update and writing it ---------------------------------------------------------------------------

static int fetch(const char *url, char *out, int cap) {
    esp_http_client_config_t c = {.url = url, .crt_bundle_attach = esp_crt_bundle_attach, .timeout_ms = 15000};
    esp_http_client_handle_t h = esp_http_client_init(&c);
    if (!h) return -1;
    int n = -1;
    if (esp_http_client_open(h, 0) == ESP_OK && esp_http_client_fetch_headers(h) >= 0 &&
        esp_http_client_get_status_code(h) == 200) {
        n = 0;
        int r;
        while (n < cap && (r = esp_http_client_read(h, out + n, cap - n)) > 0) n += r;
        if (r < 0 || (n == cap && esp_http_client_read(h, out, 1) > 0)) n = -1;   // an error, or more than fits
    }
    esp_http_client_cleanup(h);
    return n;
}

typedef struct { const esp_partition_t *part; esp_ota_handle_t h; int64_t size; } slot_t;
static bool slot_begin(void *ctx) {
    slot_t *s = ctx;
    return s->part && esp_ota_begin(s->part, (size_t)s->size, &s->h) == ESP_OK;
}
static bool slot_write(void *ctx, const uint8_t *b, size_t n) { return esp_ota_write(((slot_t *)ctx)->h, b, n) == ESP_OK; }
static bool slot_end(void *ctx) { return esp_ota_end(((slot_t *)ctx)->h) == ESP_OK; }
static void slot_abort(void *ctx) { esp_ota_abort(((slot_t *)ctx)->h); }

static ud_result_t download(const update_manifest_t *m, slot_t *slot) {
    static const ud_ops_t ops = {slot_begin, slot_write, slot_end, slot_abort, NULL};
    ud_ops_t o = ops;
    o.ctx = slot;
    ud_t d;
    memset(&d, 0, sizeof d);
    ud_result_t r = ud_begin(&d, &o, m->image_size, m->image_sha256);
    if (r != UD_BUSY) return r;
    esp_http_client_config_t c = {.url = m->url, .crt_bundle_attach = esp_crt_bundle_attach, .timeout_ms = 15000};
    esp_http_client_handle_t h = esp_http_client_init(&c);
    if (!h || esp_http_client_open(h, 0) != ESP_OK || esp_http_client_fetch_headers(h) < 0 ||
        esp_http_client_get_status_code(h) != 200) {
        if (h) esp_http_client_cleanup(h);
        ud_cancel(&d);
        return UD_SHORT;
    }
    static uint8_t buf[4096];
    int n;
    while (r == UD_BUSY && (n = esp_http_client_read(h, (char *)buf, sizeof buf)) > 0) r = ud_feed(&d, buf, (size_t)n);
    esp_http_client_cleanup(h);
    return r == UD_BUSY ? ud_finish(&d) : r;
}

static int64_t last_policy_seq(void) {
    nvs_handle_t h;
    int64_t v = 0;
    if (nvs_open(NS, NVS_READONLY, &h) == ESP_OK) { nvs_get_i64(h, "policy_seq", &v); nvs_close(h); }
    return v;
}

static bool keep_policy_seq(int64_t v) {
    nvs_handle_t h;
    if (nvs_open(NS, NVS_READWRITE, &h) != ESP_OK) return false;
    bool ok = nvs_set_i64(h, "policy_seq", v) == ESP_OK && nvs_commit(h) == ESP_OK;
    nvs_close(h);
    return ok;
}

// The manifest at the configured address, its signature verified by a key of the trust list; false when there is none
// or it does not verify.
static bool signed_manifest(const trust_key_t *keys, int nkeys, update_manifest_t *m) {
    static char body[MANIFEST_MAX + 1];
    static uint8_t sig[SIG_MAX];
    char url[sizeof CONFIG_DESKILO_OTA_MANIFEST_URL + 8];
    int n = fetch(CONFIG_DESKILO_OTA_MANIFEST_URL, body, MANIFEST_MAX);
    if (n <= 0) { trace("update: no manifest (%d)", n); return false; }
    body[n] = 0;
    // manifest.sig beside manifest.json (tools/package_release.py)
    const char *slash = strrchr(CONFIG_DESKILO_OTA_MANIFEST_URL, '/');
    if (!slash) return false;
    snprintf(url, sizeof url, "%.*smanifest.sig", (int)(slash + 1 - CONFIG_DESKILO_OTA_MANIFEST_URL), CONFIG_DESKILO_OTA_MANIFEST_URL);
    int ns = fetch(url, (char *)sig, SIG_MAX);
    if (ns <= 0) { trace("update: no signature (%d)", ns); return false; }
    const char *by = NULL;
    for (int i = 0; i < nkeys && !by; i++)
        if (update_trust_verify(keys, nkeys, keys[i].key_id, (const uint8_t *)body, (size_t)n, sig, (size_t)ns)) by = keys[i].key_id;
    if (!by) { trace("update: the manifest's signature is not of a trusted key"); return false; }
    if (!update_manifest_parse(body, m)) { trace("update: unreadable manifest"); return false; }
    if (strcmp(m->key_id, by) != 0) { trace("update: the manifest names another key than the one that signed it"); return false; }
    return true;
}

static void look_once(const trust_key_t *keys, int nkeys, ota_guard_fn guard) {
    update_manifest_t m;
    if (!signed_manifest(keys, nkeys, &m)) return;
    const char *ids[UPDATE_KEYS_MAX + 1];
    update_trust_ids(keys, nkeys, ids, UPDATE_KEYS_MAX + 1);
    const esp_partition_t *next = esp_ota_get_next_update_partition(NULL);
    update_board_t b = {.profile = BOARD_PROFILE, .chip = CONFIG_IDF_TARGET, .protocol = TILL_PROTOCOL,
                        .journal_schema = TILL_JOURNAL_SCHEMA, .slot_size = next ? next->size : 0,
                        .last_policy_seq = last_policy_seq(), .now = (int64_t)time(NULL), .keys = ids};
    if (!update_version_parse(esp_app_get_description()->version, b.ver)) { trace("update: this image has no version"); return; }
    um_verdict_t v = update_manifest_check(&m, &b);
    if (v != UM_OK) { trace("update: %s refused: %s", m.source_commit, um_reason(v)); return; }
    s_state = update_next(s_state, UE_OFFER, NULL, NULL);
    trace("update: %d.%d.%d offered (%lld bytes)", m.ver[0], m.ver[1], m.ver[2], (long long)m.image_size);
    slot_t slot = {.part = next, .size = m.image_size};
    ud_result_t r = UD_SHORT;
    for (int i = 0; i < DOWNLOAD_TRIES && r != UD_OK; i++) {
        s_state = update_next(s_state, UE_DOWNLOAD, NULL, NULL);
        r = download(&m, &slot);
        if (r != UD_OK) trace("update: the download stopped: %s", ud_reason(r));
    }
    s_state = update_next(s_state, r == UD_OK ? UE_WRITTEN : UE_WRITE_FAILED, NULL, NULL);
    if (s_state != UP_VERIFIED) { s_state = update_next(s_state, UE_DISMISS, NULL, NULL); return; }
    trace("update: written and verified; the restart waits until nothing is in flight");
    bool same = update_manifest_journal_same(&m, &b);
    for (;;) {
        up_guard_t g = {0};
        if (guard) guard(&g);
        g.journal_same = same;
        up_block_t why;
        s_state = update_next(s_state, UE_ACTIVATE, &g, &why);
        if (s_state == UP_READY_TO_REBOOT) break;
        vTaskDelay(pdMS_TO_TICKS(5000));
    }
    if (!update_may_select_slot(s_state) || esp_ota_set_boot_partition(next) != ESP_OK) {
        trace("update: the new slot could not be chosen");
        s_state = UP_FAILED;
        return;
    }
    if (!keep_policy_seq(m.policy_seq)) trace("update: the release policy could not be kept");
    trace("update: restarting into %d.%d.%d", m.ver[0], m.ver[1], m.ver[2]);
    vTaskDelay(pdMS_TO_TICKS(500));   // the trace leaves
    esp_restart();
}

static ota_guard_fn s_guard;

static void ota_task(void *arg) {
    int nkeys;
    const trust_key_t *keys = update_trust_keys(&nkeys);
    if (nkeys == 0 || !CONFIG_DESKILO_OTA_MANIFEST_URL[0]) {
        trace("update: %s", nkeys == 0 ? "no trusted key in this build: no update is taken" : "no manifest address");
        vTaskDelete(NULL);
    }
    while (s_trial) vTaskDelay(pdMS_TO_TICKS(5000));   // an image on trial is judged before it looks for another
    vTaskDelay(pdMS_TO_TICKS(60 * 1000));
    for (;;) {
        look_once(keys, nkeys, s_guard);
        for (int h = 0; h < LOOK_EVERY_HOURS; h++) vTaskDelay(pdMS_TO_TICKS(3600 * 1000));
    }
}

void ota_start(ota_guard_fn guard) {
    static bool started;
    if (started) return;
    started = true;
    s_guard = guard;
    xTaskCreate(ota_task, "ota", 8192, NULL, 2, NULL);
}
