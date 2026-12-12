// SPDX-License-Identifier: AGPL-3.0-or-later
// #4906 -- TLS from the board over its USB link, against a real TLS server behind an app that carries the frames: the
// board's configured name on a certificate of its CA is accepted and only then does a request byte go; a certificate
// for another name, a self-signed one, one signed with SHA-1 and a server offering only a weak suite (no ECDHE, no
// AEAD) are refused in the handshake, before any request byte; TLS 1.2 is the floor: a real server that speaks only
// TLS 1.1 (openssl s_server, started by run.sh) is refused; a board without a name connects nowhere; without a trusted
// clock only dates are waived. The certificates and keys are made for the run only (usb_tls_certs.sh).
#define _POSIX_C_SOURCE 200809L   // sockets, nanosleep under -std=c11 on glibc
#include <arpa/inet.h>
#include <errno.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <time.h>
#include <unistd.h>

#include "mbedtls/ctr_drbg.h"
#include "mbedtls/entropy.h"
#include "mbedtls/pk.h"
#include "mbedtls/ssl.h"
#include "mbedtls/x509_crt.h"
#include "usb_tls.h"

static int failed;
#define CHECK(c, ...) do { if (!(c)) { failed++; printf("FAIL: "); printf(__VA_ARGS__); printf("\n"); } } while (0)

static const char *g_dir;
static mbedtls_x509_crt g_ca;
static mbedtls_entropy_context g_entropy;
static mbedtls_ctr_drbg_context g_drbg;

static int host_trust(mbedtls_ssl_config *conf) {
    mbedtls_ssl_conf_ca_chain(conf, &g_ca, NULL);
    return 0;
}

// ---- the app between the cable and the server: answers `accepted`, carries data frames both ways ----
static ulm_t board;
static uint8_t to_app[1 << 16];
static size_t to_app_len;
static uint8_t server_in[1 << 16];
static size_t server_in_head, server_in_len;
static uint8_t board_stream;   // the stream the board opened, as the app saw it
static int opens_seen;
static void pause_ms(long ms) {
    struct timespec t = {.tv_sec = ms / 1000, .tv_nsec = (ms % 1000) * 1000000L};
    nanosleep(&t, NULL);
}

static int g_sock = -1;   // a TLS server in another process (an old protocol): the app carries the frames to it

static bool board_writes(void *ctx, const uint8_t *d, size_t n) {
    (void)ctx;
    if (to_app_len + n > sizeof to_app) return false;
    memcpy(to_app + to_app_len, d, n);
    to_app_len += n;
    return true;
}

static void app_says(uint8_t id, ulf_kind_t kind, const uint8_t *p, size_t n) {
    static ulf_frame_t f;
    static uint8_t wire[ULF_MAX_WIRE];
    f.stream = id;
    f.kind = kind;
    f.len = (uint16_t)n;
    if (n) memcpy(f.payload, p, n);
    size_t w = ulf_encode(&f, wire, sizeof wire);
    ulm_feed(&board, wire, w);
}

static void app_pump(void) {
    static ulf_frame_t f;
    size_t start = 0;
    for (size_t i = 0; i < to_app_len; i++) {
        if (to_app[i] != 0) continue;
        if (ulf_decode(to_app + start, i - start, &f) == ULF_OK) {
            if (f.kind == ULF_OPEN) {
                opens_seen++;
                board_stream = f.stream;
                app_says(f.stream, ULF_ACCEPTED, NULL, 0);
            } else if (f.kind == ULF_DATA && f.stream == board_stream && g_sock >= 0) {
                if (send(g_sock, f.payload, f.len, 0) != (ssize_t)f.len) printf("the socket took less than a frame\n");
            } else if (f.kind == ULF_DATA && f.stream == board_stream) {
                memcpy(server_in + server_in_head + server_in_len, f.payload, f.len);
                server_in_len += f.len;
            }
        }
        start = i + 1;
    }
    memmove(to_app, to_app + start, to_app_len - start);
    to_app_len -= start;
    if (g_sock >= 0) {
        uint8_t buf[ULF_MAX_PAYLOAD];
        ssize_t n;
        while ((n = recv(g_sock, buf, sizeof buf, 0)) > 0) app_says(board_stream, ULF_DATA, buf, (size_t)n);
        if (n == 0) { app_says(board_stream, ULF_CLOSE, NULL, 0); close(g_sock); g_sock = -1; }
    }
}

// The board against a server on 127.0.0.1:[port] that speaks only TLS 1.1: refused in the handshake, nothing written
static void old_protocol(int port) {
    static ut_t t;
    g_sock = socket(AF_INET, SOCK_STREAM, 0);
    struct sockaddr_in a = {.sin_family = AF_INET, .sin_port = htons((uint16_t)port)};
    inet_pton(AF_INET, "127.0.0.1", &a.sin_addr);
    int up = -1;
    for (int i = 0; i < 50 && up != 0; i++) {   // the server may still be starting: 5 s at most
        up = connect(g_sock, (struct sockaddr *)&a, sizeof a);
        if (up != 0) pause_ms(100);
    }
    CHECK(up == 0, "the TLS 1.1 server is reachable (errno %d)", errno);
    if (up != 0) return;
    fcntl(g_sock, F_SETFL, fcntl(g_sock, F_GETFL) | O_NONBLOCK);
    to_app_len = 0;
    ulm_init(&board, "till.example:443", board_writes, NULL);
    int stream = ulm_open(&board);
    int r = ut_start(&t, &board, stream, "till.example", host_trust, true);
    for (int i = 0; i < 500 && (r == 0 || r == MBEDTLS_ERR_SSL_WANT_READ || r == MBEDTLS_ERR_SSL_WANT_WRITE); i++) {
        app_pump();
        r = ut_handshake(&t);
        if (r == 0) break;
        pause_ms(10);
    }
    CHECK(r != 0 && r != MBEDTLS_ERR_SSL_WANT_READ && r != MBEDTLS_ERR_SSL_WANT_WRITE,
          "a server that speaks only TLS 1.1 is refused (got -0x%04x)", -r);
    CHECK(ut_write(&t, (const unsigned char *)"GET", 3) == MBEDTLS_ERR_SSL_BAD_INPUT_DATA,
          "and nothing is written to it");
    ut_free(&t);
    if (g_sock >= 0) close(g_sock);
    g_sock = -1;
}

static int srv_send(void *ctx, const unsigned char *buf, size_t n) {
    (void)ctx;
    for (size_t i = 0; i < n; i += ULF_MAX_PAYLOAD) {
        size_t k = n - i < ULF_MAX_PAYLOAD ? n - i : ULF_MAX_PAYLOAD;
        app_says(board_stream, ULF_DATA, buf + i, k);
    }
    return (int)n;
}

static int srv_recv(void *ctx, unsigned char *buf, size_t n) {
    (void)ctx;
    if (!server_in_len) return MBEDTLS_ERR_SSL_WANT_READ;
    size_t k = server_in_len < n ? server_in_len : n;
    memcpy(buf, server_in + server_in_head, k);
    server_in_head += k;
    server_in_len -= k;
    if (!server_in_len) server_in_head = 0;
    return (int)k;
}

typedef struct {
    int client;           // the handshake's end on the board: 0 or its refusal
    uint32_t verify;      // what the board found wrong with the certificate
    size_t request;       // the request bytes the server received
    int write_before;     // ut_write before the handshake
    int version;          // the negotiated version on success
} outcome_t;

// One connection: the server shows [name].crt/.key, with [suites] (or its defaults) and at most [max] protocol version
static outcome_t run(const char *name, const int *suites, mbedtls_ssl_protocol_version max, const char *host, bool clock) {
    outcome_t o = {0};
    char path[512];
    static ut_t t;
    mbedtls_x509_crt crt;
    mbedtls_pk_context key;
    mbedtls_ssl_config sc;
    mbedtls_ssl_context s;
    mbedtls_x509_crt_init(&crt);
    mbedtls_pk_init(&key);
    mbedtls_ssl_config_init(&sc);
    mbedtls_ssl_init(&s);
    snprintf(path, sizeof path, "%s/%s.crt", g_dir, name);
    CHECK(mbedtls_x509_crt_parse_file(&crt, path) == 0, "%s.crt parses", name);
    snprintf(path, sizeof path, "%s/%s.key", g_dir, name);
    CHECK(mbedtls_pk_parse_keyfile(&key, path, NULL, mbedtls_ctr_drbg_random, &g_drbg) == 0, "%s.key parses", name);
    mbedtls_ssl_config_defaults(&sc, MBEDTLS_SSL_IS_SERVER, MBEDTLS_SSL_TRANSPORT_STREAM, MBEDTLS_SSL_PRESET_DEFAULT);
    mbedtls_ssl_conf_rng(&sc, mbedtls_ctr_drbg_random, &g_drbg);
    mbedtls_ssl_conf_own_cert(&sc, &crt, &key);
    mbedtls_ssl_conf_max_tls_version(&sc, max);
    if (suites) mbedtls_ssl_conf_ciphersuites(&sc, suites);
    mbedtls_ssl_setup(&s, &sc);
    mbedtls_ssl_set_bio(&s, NULL, srv_send, srv_recv, NULL);

    to_app_len = server_in_head = server_in_len = 0;
    opens_seen = 0;
    ulm_init(&board, "till.example:443", board_writes, NULL);
    int stream = ulm_open(&board);
    o.client = ut_start(&t, &board, stream, host, host_trust, clock);
    if (o.client) goto out;
    o.write_before = ut_write(&t, (const unsigned char *)"GET", 3);
    int server = MBEDTLS_ERR_SSL_WANT_READ;
    for (int i = 0; i < 400; i++) {
        app_pump();
        o.client = ut_handshake(&t);
        app_pump();
        if (server != 0) server = mbedtls_ssl_handshake(&s);
        if (o.client != MBEDTLS_ERR_SSL_WANT_READ && o.client != MBEDTLS_ERR_SSL_WANT_WRITE) break;
    }
    o.verify = mbedtls_ssl_get_verify_result(&t.ssl);
    if (o.client == 0) {
        o.version = mbedtls_ssl_get_version_number(&t.ssl);
        ut_write(&t, (const unsigned char *)"GET / HTTP/1.1\r\n\r\n", 18);
        app_pump();
    }
    // whatever the server received as application data: a request byte
    for (int i = 0; i < 20; i++) {
        unsigned char buf[256];
        if (server != 0) server = mbedtls_ssl_handshake(&s);
        if (server != 0) { app_pump(); continue; }
        int r = mbedtls_ssl_read(&s, buf, sizeof buf);
        if (r > 0) o.request += (size_t)r;
        app_pump();
    }
out:
    ut_free(&t);
    mbedtls_ssl_free(&s);
    mbedtls_ssl_config_free(&sc);
    mbedtls_pk_free(&key);
    mbedtls_x509_crt_free(&crt);
    return o;
}

int main(int argc, char **argv) {
    if (argc != 3) { printf("usage: usb_tls_test <dir of the run's certificates> <port of a TLS 1.1 server>\n"); return 2; }
    g_dir = argv[1];
    psa_crypto_init();
    mbedtls_entropy_init(&g_entropy);
    mbedtls_ctr_drbg_init(&g_drbg);
    mbedtls_ctr_drbg_seed(&g_drbg, mbedtls_entropy_func, &g_entropy, (const unsigned char *)"srv", 3);
    mbedtls_x509_crt_init(&g_ca);
    char path[512];
    snprintf(path, sizeof path, "%s/ca.crt", g_dir);
    CHECK(mbedtls_x509_crt_parse_file(&g_ca, path) == 0, "the run's CA parses");

    outcome_t o = run("good", NULL, MBEDTLS_SSL_VERSION_TLS1_3, "till.example", true);
    CHECK(o.client == 0, "the board's own name on its CA's certificate is accepted (got -0x%04x)", -o.client);
    CHECK(o.write_before == MBEDTLS_ERR_SSL_BAD_INPUT_DATA, "nothing is written before the handshake");
    CHECK(o.request == 18, "then the request reaches the server (%zu bytes)", o.request);
    CHECK(opens_seen == 1, "over one stream");

    o = run("good", NULL, MBEDTLS_SSL_VERSION_TLS1_2, "till.example", true);
    CHECK(o.client == 0 && o.version == MBEDTLS_SSL_VERSION_TLS1_2, "a TLS 1.2 server is accepted (got -0x%04x)", -o.client);

    o = run("other", NULL, MBEDTLS_SSL_VERSION_TLS1_3, "till.example", true);
    CHECK(o.client != 0 && (o.verify & MBEDTLS_X509_BADCERT_CN_MISMATCH), "a certificate for another name is refused");
    CHECK(o.request == 0, "before any request byte (another name)");

    o = run("self", NULL, MBEDTLS_SSL_VERSION_TLS1_3, "till.example", true);
    CHECK(o.client != 0 && (o.verify & MBEDTLS_X509_BADCERT_NOT_TRUSTED), "a self-signed certificate is refused");
    CHECK(o.request == 0, "before any request byte (self-signed)");

    o = run("self", NULL, MBEDTLS_SSL_VERSION_TLS1_3, "till.example", false);
    CHECK(o.client != 0 && (o.verify & MBEDTLS_X509_BADCERT_NOT_TRUSTED), "without a trusted clock, still refused");

    o = run("sha1", NULL, MBEDTLS_SSL_VERSION_TLS1_3, "till.example", true);
    CHECK(o.client != 0 && (o.verify & MBEDTLS_X509_BADCERT_BAD_MD), "a certificate signed with SHA-1 is refused");

    static const int weak[] = {MBEDTLS_TLS_RSA_WITH_AES_128_CBC_SHA256, 0};
    o = run("rsa", weak, MBEDTLS_SSL_VERSION_TLS1_2, "till.example", true);
    CHECK(o.client != 0, "a server with only a weak suite is refused (got -0x%04x)", -o.client);
    CHECK(o.request == 0, "before any request byte (weak suite)");

    o = run("good", NULL, MBEDTLS_SSL_VERSION_TLS1_3, "", true);
    CHECK(o.client == MBEDTLS_ERR_SSL_BAD_INPUT_DATA, "a board without a configured name connects nowhere");

    old_protocol(atoi(argv[2]));

    uint32_t all = MBEDTLS_X509_BADCERT_EXPIRED | MBEDTLS_X509_BADCERT_FUTURE | MBEDTLS_X509_BADCERT_CN_MISMATCH
                   | MBEDTLS_X509_BADCERT_NOT_TRUSTED;
    CHECK(ut_flags_without_dates(all, true) == all, "with a trusted clock nothing is waived");
    CHECK(ut_flags_without_dates(all, false) == (MBEDTLS_X509_BADCERT_CN_MISMATCH | MBEDTLS_X509_BADCERT_NOT_TRUSTED),
          "without one, only the dates");

    if (failed) { printf("%d failed\n", failed); return 1; }
    printf("usb_tls: all passed\n");
    return 0;
}
