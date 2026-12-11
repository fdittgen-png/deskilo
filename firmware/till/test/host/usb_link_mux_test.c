// SPDX-License-Identifier: AGPL-3.0-or-later
// #4906 -- the board's side of its USB link, against what the app may send: a stream goes only to the board's own target
// and carries nothing before the app accepted it; anything for a stream the board did not open is ignored, a burst of
// opens from the app included; 1 MB without a delimiter and 10 000 data frames stay within fixed memory, the overflowing
// stream closed with its reason; at most two streams.
#include <stdio.h>
#include <string.h>

#include "usb_link_mux.h"

static int failed;
#define CHECK(c, ...) do { if (!(c)) { failed++; printf("FAIL: "); printf(__VA_ARGS__); printf("\n"); } } while (0)

// what the board wrote to the cable
static uint8_t cable[1 << 20];
static size_t cable_len;
static bool cable_ok = true;
static bool to_cable(void *ctx, const uint8_t *d, size_t n) {
    (void)ctx;
    if (!cable_ok || cable_len + n > sizeof cable) return false;
    memcpy(cable + cable_len, d, n);
    cable_len += n;
    return true;
}

// the frames the board wrote since [from], decoded
static int frames(size_t from, ulf_frame_t *out, int max) {
    int k = 0;
    size_t start = from;
    for (size_t i = from; i < cable_len && k < max; i++) {
        if (cable[i] != 0) continue;
        if (ulf_decode(cable + start, i - start, &out[k]) == ULF_OK) k++;
        start = i + 1;
    }
    return k;
}

// the app sends one frame
static uint8_t wire[ULF_MAX_WIRE];
static void app(ulm_t *m, uint8_t id, ulf_kind_t kind, const void *p, size_t n) {
    static ulf_frame_t f;
    f.stream = id;
    f.kind = kind;
    f.len = (uint16_t)n;
    if (n) memcpy(f.payload, p, n);
    size_t w = ulf_encode(&f, wire, sizeof wire);
    ulm_feed(m, wire, w);
}

static ulm_t m;
static ulf_frame_t got[64];
static uint8_t buf[ULM_RING];

int main(void) {
    // the board opens, to its own target; nothing goes before `accepted`
    ulm_init(&m, "ref.supabase.co:443", to_cable, NULL);
    CHECK(ulm_hello(&m, "{\"id\":\"a2fa6c72\"}"), "the hello is written");
    int s = ulm_open(&m);
    CHECK(s == 0 && ulm_state(&m, s) == ULM_OPENING, "a stream opens");
    int n = frames(0, got, 64);
    CHECK(n == 2 && got[1].kind == ULF_OPEN && got[1].len == strlen("ref.supabase.co:443")
              && !memcmp(got[1].payload, "ref.supabase.co:443", got[1].len), "the open names the board's own target");
    uint8_t id = got[1].stream;
    CHECK(!ulm_send(&m, s, (const uint8_t *)"hello", 5), "nothing is sent before the app accepted the stream");
    app(&m, id, ULF_DATA, "early", 5);
    CHECK(ulm_take(&m, s, buf, sizeof buf) == 0, "nothing is taken before the stream was accepted");
    app(&m, id, ULF_ACCEPTED, NULL, 0);
    CHECK(ulm_state(&m, s) == ULM_OPEN, "accepted, the stream is open");
    size_t mark = cable_len;
    CHECK(ulm_send(&m, s, (const uint8_t *)"\x16\x03\x01", 3), "then it sends");
    n = frames(mark, got, 64);
    CHECK(n == 1 && got[0].kind == ULF_DATA && got[0].stream == id && got[0].len == 3, "in a data frame of its stream");
    app(&m, id, ULF_DATA, "\x16\x03\x03\x00", 4);
    CHECK(ulm_take(&m, s, buf, sizeof buf) == 4 && !memcmp(buf, "\x16\x03\x03\x00", 4), "and takes what came back");

    // what the app may not do is ignored: frames for streams the board did not open, hellos and opens, 300 of them
    for (int i = 0; i < 300; i++) {
        uint8_t other = (uint8_t)(100 + i % 100);
        app(&m, other, ULF_OPEN, "evil.example:443", 16);
        app(&m, other, ULF_ACCEPTED, NULL, 0);
        app(&m, other, ULF_DATA, "x", 1);
        app(&m, other, ULF_ERROR, "y", 1);
        app(&m, 0, ULF_HELLO, "{}", 2);
    }
    CHECK(ulm_state(&m, 1) == ULM_FREE && ulm_state(&m, s) == ULM_OPEN, "300 opens from the app change nothing");
    CHECK(ulm_take(&m, s, buf, sizeof buf) == 0, "and put nothing into the board's stream");

    // two streams at most
    CHECK(ulm_open(&m) == 1, "a second stream");
    CHECK(ulm_open(&m) == -1, "no third");

    // 1 MB without a delimiter: dropped within the fixed buffer, the next frame read
    static uint8_t junk[1 << 20];
    memset(junk, 0x41, sizeof junk);
    ulm_feed(&m, junk, sizeof junk);
    CHECK(m.in_len <= sizeof m.in, "the reader holds no more than one frame");
    // the frame right after the junk ends the dropped run (its bytes are part of it); the one after is read
    app(&m, id, ULF_DATA, "lost", 4);
    app(&m, id, ULF_DATA, "ok", 2);
    CHECK(ulm_take(&m, s, buf, sizeof buf) == 2 && !memcmp(buf, "ok", 2), "after the junk, the next whole frame is read");

    // 10 000 data frames: the ring never grows, the stream ends with its reason, the app is told
    mark = cable_len;
    static uint8_t kb[1000];
    memset(kb, 7, sizeof kb);
    for (int i = 0; i < 10000; i++) app(&m, id, ULF_DATA, kb, sizeof kb);
    CHECK(m.streams[s].len <= ULM_RING, "the ring holds no more than its size");
    CHECK(ulm_state(&m, s) == ULM_CLOSED && !strcmp(m.streams[s].why, "overflow"), "the overflowing stream is closed");
    n = frames(mark, got, 64);
    CHECK(n >= 1 && got[0].kind == ULF_ERROR && got[0].stream == id, "and the app is told");

    // the app's error ends a stream with its reason; a close frees the slot
    int t = 1;
    uint8_t id2 = m.streams[t].id;
    app(&m, id2, ULF_ERROR, "host_refused", 12);
    CHECK(ulm_state(&m, t) == ULM_CLOSED && !strcmp(m.streams[t].why, "host_refused"), "the app's refusal is kept");
    ulm_close(&m, t);
    CHECK(ulm_state(&m, t) == ULM_FREE, "a closed slot is free again");
    CHECK(ulm_open(&m) >= 0, "and opens again");

    // a cable that is gone: nothing opens
    cable_ok = false;
    ulm_close(&m, 0);
    ulm_close(&m, 1);
    CHECK(ulm_open(&m) == -1, "without a cable nothing opens");

    if (failed) { printf("%d failed\n", failed); return 1; }
    printf("usb_link_mux: all passed\n");
    return 0;
}
