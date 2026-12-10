// SPDX-License-Identifier: AGPL-3.0-or-later
// #4460 (E09) -- an image written into the inactive slot as it arrives, and judged whole before the slot is closed. The
// bytes are counted and hashed on the way: more than the manifest's length stops the write at once; fewer, or another
// SHA-256, abort the slot. Only a whole, matching image is closed (the slot's own image checks); choosing it as the boot
// slot is the caller's next step, and only then (update_may_select_slot). An interrupted or refused write never touches the
// running slot, and the next attempt starts the slot again from its first byte. mbedTLS only: the host tests use it.
#pragma once
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#include "mbedtls/sha256.h"

typedef struct {
    bool (*begin)(void *ctx);                                 // open the inactive slot for writing
    bool (*write)(void *ctx, const uint8_t *b, size_t n);     // write the next bytes
    bool (*end)(void *ctx);                                   // close it: the slot checks the image it holds
    void (*abort)(void *ctx);                                 // give the slot up; nothing of it is used
    void *ctx;
} ud_ops_t;

typedef enum {
    UD_OK,
    UD_BUSY,       // still writing
    UD_BEGIN,      // the slot could not be opened
    UD_WRITE,      // a write failed
    UD_TOO_LONG,   // more bytes than the manifest names
    UD_SHORT,      // the stream ended before the manifest's length
    UD_HASH,       // another image than the manifest's
    UD_END,        // the slot refused the image it holds
    UD_BAD_HASH,   // the manifest's hash is not 64 hex
} ud_result_t;

typedef struct {
    const ud_ops_t *ops;
    int64_t want, got;
    uint8_t want_hash[32];
    mbedtls_sha256_context sha;
    bool open;
    ud_result_t state;
} ud_t;

// Starts writing an image of [size] bytes whose SHA-256 is [sha_hex]; UD_BUSY when the slot is open.
ud_result_t ud_begin(ud_t *d, const ud_ops_t *ops, int64_t size, const char *sha_hex);
// The next [n] bytes; UD_BUSY while it goes on, the reason once it stopped (the slot is then given up).
ud_result_t ud_feed(ud_t *d, const uint8_t *b, size_t n);
// The stream ended: UD_OK when the image is whole and the manifest's, and the slot took it; else the slot is given up.
ud_result_t ud_finish(ud_t *d);
// Gives the slot up (an interrupted download); nothing of it is used.
void ud_cancel(ud_t *d);
// The result as a trace word ("hash").
const char *ud_reason(ud_result_t r);
