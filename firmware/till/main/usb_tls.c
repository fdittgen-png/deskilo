// SPDX-License-Identifier: AGPL-3.0-or-later
// #4906 -- TLS from the board over its USB link (usb_tls.h).
#define MBEDTLS_ALLOW_PRIVATE_ACCESS
#include "usb_tls.h"

#include <string.h>

#include "mbedtls/error.h"
#include "mbedtls/net_sockets.h"
#include "psa/crypto.h"

// ECDHE and AEAD only; TLS 1.3's suites where the build has it
static const int k_suites[] = {
#if defined(MBEDTLS_SSL_PROTO_TLS1_3)
    MBEDTLS_TLS1_3_AES_128_GCM_SHA256,
    MBEDTLS_TLS1_3_AES_256_GCM_SHA384,
    MBEDTLS_TLS1_3_CHACHA20_POLY1305_SHA256,
#endif
    MBEDTLS_TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256,
    MBEDTLS_TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384,
    MBEDTLS_TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256,
    MBEDTLS_TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256,
    MBEDTLS_TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384,
    MBEDTLS_TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256,
    0,
};

uint32_t ut_flags_without_dates(uint32_t flags, bool clock_trusted) {
    if (clock_trusted) return flags;
    return flags & ~(uint32_t)(MBEDTLS_X509_BADCERT_EXPIRED | MBEDTLS_X509_BADCERT_FUTURE | MBEDTLS_X509_BADCRL_EXPIRED
                               | MBEDTLS_X509_BADCRL_FUTURE);
}

static int verify(void *ctx, mbedtls_x509_crt *crt, int depth, uint32_t *flags) {
    ut_t *t = ctx;
    if (t->inner) {
        int r = t->inner(t->inner_ctx, crt, depth, flags);
        if (r) return r;
    }
    *flags = ut_flags_without_dates(*flags, t->clock_trusted);
    return 0;
}

static int bio_send(void *ctx, const unsigned char *buf, size_t n) {
    ut_t *t = ctx;
    ulm_state_t s = ulm_state(t->mux, t->stream);
    if (s == ULM_OPENING) return MBEDTLS_ERR_SSL_WANT_WRITE;   // not before the app accepted the stream
    if (s != ULM_OPEN) return MBEDTLS_ERR_NET_CONN_RESET;
    return ulm_send(t->mux, t->stream, buf, n) ? (int)n : MBEDTLS_ERR_NET_SEND_FAILED;
}

static int bio_recv(void *ctx, unsigned char *buf, size_t n) {
    ut_t *t = ctx;
    size_t k = ulm_take(t->mux, t->stream, buf, n);
    if (k) return (int)k;
    ulm_state_t s = ulm_state(t->mux, t->stream);
    if (s == ULM_OPENING || s == ULM_OPEN) return MBEDTLS_ERR_SSL_WANT_READ;
    return MBEDTLS_ERR_NET_CONN_RESET;   // the stream ended: closed, refused or overflowed
}

int ut_start(ut_t *t, ulm_t *mux, int stream, const char *host, ut_trust_fn trust, bool clock_trusted) {
    memset(t, 0, sizeof *t);
    t->mux = mux;
    t->stream = stream;
    t->clock_trusted = clock_trusted;
    mbedtls_ssl_init(&t->ssl);
    mbedtls_ssl_config_init(&t->conf);
    mbedtls_entropy_init(&t->entropy);
    mbedtls_ctr_drbg_init(&t->drbg);
    if (!host || !*host) return MBEDTLS_ERR_SSL_BAD_INPUT_DATA;   // no name, no connection: the name is what is checked
    psa_status_t ps = psa_crypto_init();
    if (ps != PSA_SUCCESS) return MBEDTLS_ERR_SSL_HW_ACCEL_FAILED;
    int r = mbedtls_ctr_drbg_seed(&t->drbg, mbedtls_entropy_func, &t->entropy, (const unsigned char *)"usb_tls", 7);
    if (!r) r = mbedtls_ssl_config_defaults(&t->conf, MBEDTLS_SSL_IS_CLIENT, MBEDTLS_SSL_TRANSPORT_STREAM,
                                            MBEDTLS_SSL_PRESET_DEFAULT);
    if (r) return r;
    mbedtls_ssl_conf_rng(&t->conf, mbedtls_ctr_drbg_random, &t->drbg);
    mbedtls_ssl_conf_authmode(&t->conf, MBEDTLS_SSL_VERIFY_REQUIRED);
    mbedtls_ssl_conf_min_tls_version(&t->conf, MBEDTLS_SSL_VERSION_TLS1_2);
    mbedtls_ssl_conf_ciphersuites(&t->conf, k_suites);
    if ((r = trust(&t->conf))) return r;
    t->inner = t->conf.f_vrfy;   // the bundle's verifier, when the trust anchors installed one
    t->inner_ctx = t->conf.p_vrfy;
    mbedtls_ssl_conf_verify(&t->conf, verify, t);
    if ((r = mbedtls_ssl_setup(&t->ssl, &t->conf))) return r;
    if ((r = mbedtls_ssl_set_hostname(&t->ssl, host))) return r;
    mbedtls_ssl_set_bio(&t->ssl, t, bio_send, bio_recv, NULL);
    return 0;
}

int ut_handshake(ut_t *t) {
    if (t->handshaken) return 0;
    int r = mbedtls_ssl_handshake(&t->ssl);
    if (!r) t->handshaken = true;
    return r;
}

int ut_write(ut_t *t, const unsigned char *buf, size_t n) {
    if (!t->handshaken) return MBEDTLS_ERR_SSL_BAD_INPUT_DATA;   // no request byte before the server was verified
    return mbedtls_ssl_write(&t->ssl, buf, n);
}

int ut_read(ut_t *t, unsigned char *buf, size_t n) {
    if (!t->handshaken) return MBEDTLS_ERR_SSL_BAD_INPUT_DATA;
    return mbedtls_ssl_read(&t->ssl, buf, n);
}

void ut_free(ut_t *t) {
    mbedtls_ssl_free(&t->ssl);
    mbedtls_ssl_config_free(&t->conf);
    mbedtls_ctr_drbg_free(&t->drbg);
    mbedtls_entropy_free(&t->entropy);
}
