// SPDX-License-Identifier: AGPL-3.0-or-later
// #4460 ota_fault_injection_test (components/ota/update_download.c): an image is written into the inactive slot and closed
// only when it is whole and the manifest's. An interrupted stream, a failed write, more bytes than named, another hash or a
// slot that refuses the image give the slot up and close nothing; the running slot is never written, and a retry starts the
// slot again from its first byte. Choosing the boot slot is allowed only once verified (update_controller).
// Run: ./run.sh (exit 0 = all passed).
#include <stdio.h>
#include <string.h>
#include "mbedtls/sha256.h"
#include "update_controller.h"
#include "update_download.h"

static int failed, passed;
#define CHECK(cond, what) do { if (cond) passed++; else { failed++; printf("FAIL %s:%d %s\n", __FILE__, __LINE__, what); } } while (0)

// The inactive slot as the test sees it: what was written, opened, closed or given up; [fail_*] inject a fault.
typedef struct {
    uint8_t data[4096];
    size_t len;
    int begins, ends, aborts;
    bool fail_begin, fail_write_at_half, fail_end;
    size_t size;
} slot_t;
static bool s_begin(void *c) { slot_t *s = c; s->begins++; s->len = 0; return !s->fail_begin; }
static bool s_write(void *c, const uint8_t *b, size_t n) {
    slot_t *s = c;
    if (s->fail_write_at_half && s->len + n > s->size / 2) return false;
    memcpy(s->data + s->len, b, n);
    s->len += n;
    return true;
}
static bool s_end(void *c) { slot_t *s = c; s->ends++; return !s->fail_end; }
static void s_abort(void *c) { ((slot_t *)c)->aborts++; }

static uint8_t image[3000];
static char hash_hex[65];

static ud_result_t run(slot_t *s, size_t send, const char *hash, int64_t size) {
    ud_ops_t ops = {s_begin, s_write, s_end, s_abort, s};
    ud_t d;
    memset(&d, 0, sizeof d);
    ud_result_t r = ud_begin(&d, &ops, size, hash);
    for (size_t at = 0; r == UD_BUSY && at < send; at += 512) {
        size_t n = send - at < 512 ? send - at : 512;
        r = ud_feed(&d, image + at, n);
    }
    return r == UD_BUSY ? ud_finish(&d) : r;
}

int main(void) {
    for (unsigned i = 0; i < sizeof image; i++) image[i] = (uint8_t)(i * 31 + 7);
    uint8_t h[32];
    mbedtls_sha256(image, sizeof image, h, 0);
    for (int i = 0; i < 32; i++) sprintf(hash_hex + 2 * i, "%02x", h[i]);
    const int64_t size = sizeof image;

    slot_t s = {.size = sizeof image};
    CHECK(run(&s, sizeof image, hash_hex, size) == UD_OK, "a whole image of the manifest's hash is taken");
    CHECK(s.ends == 1 && s.aborts == 0 && s.len == sizeof image && !memcmp(s.data, image, sizeof image), "written whole, closed");

    s = (slot_t){.size = sizeof image};
    CHECK(run(&s, 1024, hash_hex, size) == UD_SHORT, "an interrupted stream is refused");
    CHECK(s.ends == 0 && s.aborts == 1, "the slot is given up, never closed");
    CHECK(run(&s, sizeof image, hash_hex, size) == UD_OK && s.begins == 2 && s.len == sizeof image, "a retry starts again, whole");

    s = (slot_t){.size = sizeof image, .fail_write_at_half = true};
    CHECK(run(&s, sizeof image, hash_hex, size) == UD_WRITE && s.ends == 0 && s.aborts == 1, "a failed write gives the slot up");

    s = (slot_t){.size = sizeof image};
    CHECK(run(&s, sizeof image, hash_hex, size - 1) == UD_TOO_LONG && s.ends == 0 && s.aborts == 1, "more bytes than named stop it");

    char other[65];
    memcpy(other, hash_hex, sizeof other);
    other[0] = other[0] == '0' ? '1' : '0';
    s = (slot_t){.size = sizeof image};
    CHECK(run(&s, sizeof image, other, size) == UD_HASH && s.ends == 0 && s.aborts == 1, "another image than the manifest's");

    s = (slot_t){.size = sizeof image, .fail_end = true};
    CHECK(run(&s, sizeof image, hash_hex, size) == UD_END && s.ends == 1, "a slot that refuses the image is not taken");

    s = (slot_t){.size = sizeof image, .fail_begin = true};
    CHECK(run(&s, sizeof image, hash_hex, size) == UD_BEGIN && s.ends == 0 && s.len == 0, "a slot that does not open: nothing written");

    s = (slot_t){.size = sizeof image};
    CHECK(run(&s, sizeof image, "zz", size) == UD_BAD_HASH && s.begins == 0, "a malformed hash never opens the slot");

    // the boot slot is chosen only after a verified write; a failed one leaves the boot selection as it was
    up_state_t st = update_next(UP_OFFERED, UE_DOWNLOAD, NULL, NULL);
    CHECK(!update_may_select_slot(st), "not while downloading");
    CHECK(!update_may_select_slot(update_next(st, UE_WRITE_FAILED, NULL, NULL)), "not after a failed write");
    CHECK(update_may_select_slot(update_next(st, UE_WRITTEN, NULL, NULL)), "once written and verified");

    printf("ota_fault_injection_test: %d passed, %d failed\n", passed, failed);
    return failed ? 1 : 0;
}
