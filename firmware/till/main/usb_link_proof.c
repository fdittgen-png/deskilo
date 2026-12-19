// SPDX-License-Identifier: AGPL-3.0-or-later
// #5124 -- the board's answer to the app's challenge (usb_link_proof.h).
#include "usb_link_proof.h"

#include <stdbool.h>
#include <stdio.h>
#include <string.h>

#include "mbedtls/md.h"

#define PROOF_LABEL "deskilo-usb-proof-v1\n"

static int nibble(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    return -1;
}

// A text that goes into the JSON as it is: printable, no quote, no backslash, not empty.
// The length of [s], or [max] + 1 when it is longer than [max]; never reads past its end (no strnlen: strict C11).
static size_t bounded_len(const char *s, size_t max) {
    size_t n = 0;
    while (n <= max && s[n]) n++;
    return n;
}

static bool plain(const char *s, size_t max) {
    size_t n = bounded_len(s, max);
    if (n == 0 || n > max) return false;
    for (size_t i = 0; i < n; i++) {
        unsigned char c = (unsigned char)s[i];
        if (c < 0x20 || c > 0x7e || c == '"' || c == '\\') return false;
    }
    return true;
}

static void hex(const uint8_t *in, size_t n, char *out) {
    static const char digits[] = "0123456789abcdef";
    for (size_t i = 0; i < n; i++) {
        out[2 * i] = digits[in[i] >> 4];
        out[2 * i + 1] = digits[in[i] & 0x0f];
    }
    out[2 * n] = 0;
}

size_t ulp_answer(const uint8_t *challenge, size_t n, const char *id, const char *host, const char *secret_hash_hex,
                  char *out, size_t cap) {
    if (!challenge || n < ULP_MIN_CHALLENGE || n > ULP_MAX_CHALLENGE || !plain(id, 64) || !plain(host, 95)) return 0;
    if (!secret_hash_hex || bounded_len(secret_hash_hex, 64) != 64) return 0;
    uint8_t key[32];
    for (int i = 0; i < 32; i++) {
        int hi = nibble(secret_hash_hex[2 * i]), lo = nibble(secret_hash_hex[2 * i + 1]);
        if (hi < 0 || lo < 0) return 0;
        key[i] = (uint8_t)(hi << 4 | lo);
    }
    char c_hex[2 * ULP_MAX_CHALLENGE + 1];
    hex(challenge, n, c_hex);
    char msg[sizeof PROOF_LABEL + sizeof c_hex + 64 + 96 + 2];
    int m = snprintf(msg, sizeof msg, PROOF_LABEL "%s\n%s\n%s", c_hex, id, host);
    if (m <= 0 || (size_t)m >= sizeof msg) return 0;
    uint8_t mac[32];
    const mbedtls_md_info_t *sha = mbedtls_md_info_from_type(MBEDTLS_MD_SHA256);
    int rc = sha ? mbedtls_md_hmac(sha, key, sizeof key, (const unsigned char *)msg, (size_t)m, mac) : -1;
    memset(key, 0, sizeof key);
    if (rc != 0) return 0;
    char mac_hex[65];
    hex(mac, sizeof mac, mac_hex);
    int w = snprintf(out, cap, "{\"c\":\"%s\",\"id\":\"%s\",\"host\":\"%s\",\"mac\":\"%s\"}", c_hex, id, host, mac_hex);
    return w > 0 && (size_t)w < cap ? (size_t)w : 0;
}
