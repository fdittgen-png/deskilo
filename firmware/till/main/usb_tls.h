// SPDX-License-Identifier: AGPL-3.0-or-later
// #4906 -- TLS from the board to its installation over a stream of its USB link (usb_link_mux.h): the app on the computer
// carries ciphertext only. The board checks the server as it does on Wi-Fi: the chain against its CA bundle, the name it
// was configured with (never one from the cable), TLS 1.2 or later with ECDHE and AEAD suites only. Nothing is written
// before the handshake succeeded. Host-tested against a local TLS server (test/host/usb_tls_test.c).
#pragma once
#include <stdbool.h>
#include <stddef.h>

#include "mbedtls/ctr_drbg.h"
#include "mbedtls/entropy.h"
#include "mbedtls/ssl.h"
#include "usb_link_mux.h"

// Gives the configuration its trust anchors: esp_crt_bundle_attach on the board, a test CA on the host.
typedef int (*ut_trust_fn)(mbedtls_ssl_config *conf);

typedef struct {
    mbedtls_ssl_context ssl;
    mbedtls_ssl_config conf;
    mbedtls_entropy_context entropy;
    mbedtls_ctr_drbg_context drbg;
    ulm_t *mux;
    int stream;
    bool clock_trusted;   // false until the board has its time from its RTC or a verified answer: dates are not checked
    bool handshaken;
    // the verifier the trust anchors installed, which ours runs first
    int (*inner)(void *, mbedtls_x509_crt *, int, uint32_t *);
    void *inner_ctx;
} ut_t;

// Prepares TLS to [host] (the board's configured server name) over [stream] of [mux]; 0, or an mbedTLS error.
int ut_start(ut_t *t, ulm_t *mux, int stream, const char *host, ut_trust_fn trust, bool clock_trusted);
// Advances the handshake: 0 once done, MBEDTLS_ERR_SSL_WANT_READ / _WANT_WRITE while it waits for the cable, else the
// refusal (the server's name, its chain, the protocol or the suites).
int ut_handshake(ut_t *t);
// Writes once the handshake succeeded; before, MBEDTLS_ERR_SSL_BAD_INPUT_DATA and nothing goes onto the cable.
int ut_write(ut_t *t, const unsigned char *buf, size_t n);
int ut_read(ut_t *t, unsigned char *buf, size_t n);
void ut_free(ut_t *t);
// The verifier's date rule alone: without a trusted clock a certificate's dates are not held against it, everything
// else is. (Exposed for its host test.)
uint32_t ut_flags_without_dates(uint32_t flags, bool clock_trusted);
