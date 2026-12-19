// SPDX-License-Identifier: AGPL-3.0-or-later
// #4906 -- the board's USB link wired (usb_link_net.h). The mux is one static instance: a reader task feeds it what the
// cable brings, and a request uses it step by step; every call into it holds one lock, so it is never used by two at once.
// The target and the TLS server name come from one parse of the board's configured address; the CA bundle checks the
// chain; nothing (the board's proof included) is written before the handshake succeeded; the clock is trusted only from
// a valid RTC or from the Date of an answer read over a verified connection, never from the computer.
#include "usb_link_net.h"

#include <stdio.h>
#include <string.h>
#include <sys/time.h>
#include <time.h>

#include "driver/usb_serial_jtag.h"
#include "esp_crt_bundle.h"
#include "esp_log.h"
#include "esp_timer.h"
#include "freertos/FreeRTOS.h"
#include "freertos/semphr.h"
#include "freertos/task.h"
#include "usb_http.h"
#include "usb_link_hello.h"
#include "usb_link_mux.h"
#include "usb_link_proof.h"
#include "usb_tls.h"
#include "mbedtls/x509_crt.h"

static const char *TAG = "usb_link";

#define LINK_WAIT_MS 15000            // how long a request waits for the computer, the handshake or the answer
#define HELLO_EVERY_US (5LL * 1000000) // the hello is said again: an app that starts later still names the board
#define CLOCK_VALID 1700000000LL      // a time before this is no time

static ulm_t s_mux;
static SemaphoreHandle_t s_lock;     // every call into the mux
static SemaphoreHandle_t s_request;  // one request at a time
static char s_host[96], s_base[96];
static char s_fw[33];
// what the hello says beside the board's id: its link and, once its first screen is drawn, ready (usb_link_hello.h).
// Set by the network's and the screen's tasks, read by the reader's: under their own short lock, since they may be set
// before the link starts
static portMUX_TYPE s_said_lock = portMUX_INITIALIZER_UNLOCKED;
static char s_said_link[8], s_said_role[8];
static int s_said_rev;
static char s_id[37], s_secret_hash[65];   // #5124: what the challenge is answered with (the hash is the QR's, no secret)
static bool s_up;

static bool cable_write(void *ctx, const uint8_t *data, size_t n) {
    return usb_serial_jtag_write_bytes(data, n, pdMS_TO_TICKS(500)) == (int)n;
}

// #5124 -- the app's challenge, answered under the lock the reader holds while it feeds the mux
static size_t answer_challenge(void *ctx, const uint8_t *challenge, size_t n, char *out, size_t cap) {
    return ulp_answer(challenge, n, s_id, s_host, s_secret_hash, out, cap);
}

static void reader_task(void *arg) {
    static uint8_t buf[512];
    int64_t said = 0;
    for (;;) {
        int n = usb_serial_jtag_read_bytes(buf, sizeof buf, pdMS_TO_TICKS(100));
        xSemaphoreTake(s_lock, portMAX_DELAY);
        if (n > 0) ulm_feed(&s_mux, buf, (size_t)n);
        if (esp_timer_get_time() - said > HELLO_EVERY_US) {
            char hello[192], link[8], role[8];
            int rev;
            taskENTER_CRITICAL(&s_said_lock);
            memcpy(link, s_said_link, sizeof link);
            memcpy(role, s_said_role, sizeof role);
            rev = s_said_rev;
            taskEXIT_CRITICAL(&s_said_lock);
            const ulh_t h = {.id = s_id, .fw = s_fw, .link = link[0] ? link : NULL, .role = role[0] ? role : NULL, .rev = rev};
            if (ulh_write(&h, hello, sizeof hello)) ulm_hello(&s_mux, hello);
            said = esp_timer_get_time();
        }
        xSemaphoreGive(s_lock);
    }
}

bool usb_link_start(const char *server_url, const char *device_id, const char *secret_hash, const char *firmware) {
    if (s_up) return true;
    // one parse of the configured address names both where streams go and the name TLS checks
    if (!uh_split_url(server_url, s_host, sizeof s_host, s_base, sizeof s_base)) {
        ESP_LOGE(TAG, "the server address cannot be reached over the link");
        return false;
    }
    usb_serial_jtag_driver_config_t cfg = {.rx_buffer_size = 4096, .tx_buffer_size = 4096};
    if (usb_serial_jtag_driver_install(&cfg) != ESP_OK) {
        ESP_LOGE(TAG, "the USB port cannot be used");
        return false;
    }
    char target[104];
    snprintf(target, sizeof target, "%s:443", s_host);
    snprintf(s_fw, sizeof s_fw, "%s", firmware);
    s_lock = xSemaphoreCreateMutex();
    s_request = xSemaphoreCreateMutex();
    ulm_init(&s_mux, target, cable_write, NULL);
    snprintf(s_id, sizeof s_id, "%s", device_id);
    snprintf(s_secret_hash, sizeof s_secret_hash, "%s", secret_hash);
    ulm_on_challenge(&s_mux, answer_challenge, NULL);
    s_up = xTaskCreate(reader_task, "usb_link", 4096, NULL, 5, NULL) == pdPASS;
    return s_up;
}

void usb_link_state(const char *link) {
    taskENTER_CRITICAL(&s_said_lock);
    snprintf(s_said_link, sizeof s_said_link, "%s", link ? link : "");
    taskEXIT_CRITICAL(&s_said_lock);
}

void usb_link_ready(const char *role, int rev) {
    taskENTER_CRITICAL(&s_said_lock);
    snprintf(s_said_role, sizeof s_said_role, "%s", role ? role : "");
    s_said_rev = rev;
    taskEXIT_CRITICAL(&s_said_lock);
}

static int trust(mbedtls_ssl_config *conf) { return esp_crt_bundle_attach(conf) == ESP_OK ? 0 : -1; }

static bool clock_trusted(void) { return (long long)time(NULL) > CLOCK_VALID; }

static long long x509_epoch(const mbedtls_x509_time *t) { return uh_epoch(t->year, t->mon, t->day, t->hour, t->min, t->sec); }

// Whether [date] lies within the validity of the certificate the server presented on [t]; false without one.
static bool date_in_certificate(ut_t *t, long long date) {
    const mbedtls_x509_crt *crt = mbedtls_ssl_get_peer_cert(&t->ssl);
    return crt && date >= x509_epoch(&crt->valid_from) && date <= x509_epoch(&crt->valid_to);
}

static bool timed_out(int64_t started) { return esp_timer_get_time() - started > LINK_WAIT_MS * 1000LL; }

// Waits until the app accepted the stream; false when it refused it, the cable went or it took too long.
static bool wait_accepted(int s, int64_t started) {
    for (;;) {
        xSemaphoreTake(s_lock, portMAX_DELAY);
        ulm_state_t st = ulm_state(&s_mux, s);
        xSemaphoreGive(s_lock);
        if (st == ULM_OPEN) return true;
        if (st != ULM_OPENING || timed_out(started)) return false;
        vTaskDelay(pdMS_TO_TICKS(10));
    }
}

// Runs [step] under the lock until it stops waiting for the cable; its last result.
static int until_done(ut_t *t, int (*step)(ut_t *, void *), void *arg, int64_t started) {
    for (;;) {
        xSemaphoreTake(s_lock, portMAX_DELAY);
        int rc = step(t, arg);
        xSemaphoreGive(s_lock);
        if (rc != MBEDTLS_ERR_SSL_WANT_READ && rc != MBEDTLS_ERR_SSL_WANT_WRITE) return rc;
        if (timed_out(started)) return -1;
        vTaskDelay(pdMS_TO_TICKS(5));
    }
}

static int step_handshake(ut_t *t, void *arg) { return ut_handshake(t); }

typedef struct {
    const unsigned char *buf;
    size_t n;
} chunk_t;

static int step_write(ut_t *t, void *arg) {
    chunk_t *c = arg;
    return ut_write(t, c->buf, c->n);
}

// Writes [n] bytes whole; false when the connection failed.
static bool write_all(ut_t *t, const char *data, size_t n, int64_t started) {
    while (n > 0) {
        chunk_t c = {(const unsigned char *)data, n};
        int w = until_done(t, step_write, &c, started);
        if (w <= 0) return false;
        data += w;
        n -= (size_t)w;
    }
    return true;
}

int usb_link_http(const char *method, const char *path, const char *anon, const char *body, char *out, size_t cap) {
    if (!s_up || cap == 0) return -1;
    static char full[640], head[1024];
    static unsigned char in[1024];
    static ut_t tls;
    if (snprintf(full, sizeof full, "%s%s", s_base, path) >= (int)sizeof full) return -1;
    const size_t body_len = body ? strlen(body) : 0;
    const size_t head_len = uhr_write(head, sizeof head, method, s_host, full, anon, body_len);
    if (head_len == 0) return -1;

    xSemaphoreTake(s_request, portMAX_DELAY);
    const int64_t started = esp_timer_get_time();
    int status = -1;
    xSemaphoreTake(s_lock, portMAX_DELAY);
    int s = ulm_open(&s_mux);
    xSemaphoreGive(s_lock);
    if (s < 0) { xSemaphoreGive(s_request); return -1; }

    memset(&tls, 0, sizeof tls);
    const bool trusted = clock_trusted();
    bool started_tls = false;
    if (wait_accepted(s, started)) {
        xSemaphoreTake(s_lock, portMAX_DELAY);
        int rc = ut_start(&tls, &s_mux, s, s_host, trust, trusted);
        xSemaphoreGive(s_lock);
        started_tls = true;
        if (rc == 0 && until_done(&tls, step_handshake, NULL, started) == 0 && write_all(&tls, head, head_len, started)
            && (body_len == 0 || write_all(&tls, body, body_len, started))) {
            uhp_t p;
            uhp_init(&p, out, cap);
            uhp_result_t r = UHP_MORE;
            while (r == UHP_MORE && !timed_out(started)) {
                xSemaphoreTake(s_lock, portMAX_DELAY);
                int n = ut_read(&tls, in, sizeof in);
                xSemaphoreGive(s_lock);
                if (n > 0) {
                    r = uhp_feed(&p, (const char *)in, (size_t)n);
                } else if (n == MBEDTLS_ERR_SSL_WANT_READ || n == MBEDTLS_ERR_SSL_WANT_WRITE) {
                    vTaskDelay(pdMS_TO_TICKS(5));
                } else if (n == 0 || n == MBEDTLS_ERR_SSL_PEER_CLOSE_NOTIFY) {
                    r = uhp_finish(&p);   // the server closed the TLS session in order: an answer that runs to the end is whole
                    break;
                } else {
                    r = UHP_E_BAD;        // any other end (the stream reset, the cable cut) is no answer, never a short one
                    break;
                }
            }
            if (r == UHP_DONE) {
                status = p.status;
                // the clock from an answer read over a verified connection, once, and only a time the server's own
                // certificate is valid at (its dates were not checked without a clock): never from the computer
                if (!trusted && p.date > CLOCK_VALID && date_in_certificate(&tls, p.date)) {
                    struct timeval tv = {.tv_sec = (time_t)p.date};
                    settimeofday(&tv, NULL);
                }
            } else if (r == UHP_E_TOO_LONG) {
                ESP_LOGW(TAG, "an answer past the board's buffer was not read");
            }
        }
    }
    xSemaphoreTake(s_lock, portMAX_DELAY);
    if (started_tls) ut_free(&tls);
    ulm_close(&s_mux, s);
    xSemaphoreGive(s_lock);
    xSemaphoreGive(s_request);
    return status;
}
