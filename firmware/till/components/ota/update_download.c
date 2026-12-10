// SPDX-License-Identifier: AGPL-3.0-or-later
#include "update_download.h"

#include <string.h>

static int hexval(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    return -1;
}

static ud_result_t stop(ud_t *d, ud_result_t why) {
    if (d->open) {
        d->ops->abort(d->ops->ctx);
        mbedtls_sha256_free(&d->sha);
        d->open = false;
    }
    d->state = why;
    return why;
}

ud_result_t ud_begin(ud_t *d, const ud_ops_t *ops, int64_t size, const char *sha_hex) {
    if (d->open) stop(d, UD_SHORT);   // an earlier attempt still open is given up first
    memset(d, 0, sizeof *d);
    d->ops = ops;
    d->want = size;
    if (!sha_hex || strlen(sha_hex) != 64 || size <= 0) return d->state = UD_BAD_HASH;
    for (int i = 0; i < 32; i++) {
        int hi = hexval(sha_hex[2 * i]), lo = hexval(sha_hex[2 * i + 1]);
        if (hi < 0 || lo < 0) return d->state = UD_BAD_HASH;
        d->want_hash[i] = (uint8_t)(hi << 4 | lo);
    }
    if (!ops->begin(ops->ctx)) return d->state = UD_BEGIN;
    mbedtls_sha256_init(&d->sha);
    mbedtls_sha256_starts(&d->sha, 0);
    d->open = true;
    return d->state = UD_BUSY;
}

ud_result_t ud_feed(ud_t *d, const uint8_t *b, size_t n) {
    if (!d->open) return d->state == UD_BUSY ? UD_WRITE : d->state;
    if ((int64_t)n > d->want - d->got) return stop(d, UD_TOO_LONG);
    mbedtls_sha256_update(&d->sha, b, n);
    if (!d->ops->write(d->ops->ctx, b, n)) return stop(d, UD_WRITE);
    d->got += (int64_t)n;
    return UD_BUSY;
}

ud_result_t ud_finish(ud_t *d) {
    if (!d->open) return d->state == UD_BUSY ? UD_WRITE : d->state;
    if (d->got != d->want) return stop(d, UD_SHORT);
    uint8_t got[32];
    mbedtls_sha256_finish(&d->sha, got);
    if (memcmp(got, d->want_hash, sizeof got) != 0) return stop(d, UD_HASH);
    mbedtls_sha256_free(&d->sha);
    d->open = false;
    return d->state = d->ops->end(d->ops->ctx) ? UD_OK : UD_END;
}

void ud_cancel(ud_t *d) { stop(d, UD_SHORT); }

const char *ud_reason(ud_result_t r) {
    switch (r) {
        case UD_OK: return "ok";
        case UD_BUSY: return "busy";
        case UD_BEGIN: return "begin";
        case UD_WRITE: return "write";
        case UD_TOO_LONG: return "too_long";
        case UD_SHORT: return "short";
        case UD_HASH: return "hash";
        case UD_END: return "end";
        case UD_BAD_HASH: return "bad_hash";
    }
    return "unknown";
}
