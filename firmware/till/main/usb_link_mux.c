// SPDX-License-Identifier: AGPL-3.0-or-later
// #4906 -- the board's side of its USB link (usb_link_mux.h).
#include "usb_link_mux.h"

#include <string.h>

void ulm_init(ulm_t *m, const char *target, ulm_write_fn write, void *ctx) {
    memset(m, 0, sizeof *m);
    strncpy(m->target, target, sizeof m->target - 1);
    m->write = write;
    m->ctx = ctx;
    m->next_id = 1;
}

static bool put(ulm_t *m, uint8_t id, ulf_kind_t kind, const uint8_t *data, size_t n) {
    static ulf_frame_t f;   // one frame at a time: the link is driven by one task
    if (n > ULF_MAX_PAYLOAD) return false;
    f.stream = id;
    f.kind = kind;
    f.len = (uint16_t)n;
    if (n) memcpy(f.payload, data, n);
    size_t w = ulf_encode(&f, m->out, sizeof m->out);
    return w && m->write(m->ctx, m->out, w);
}

void ulm_on_challenge(ulm_t *m, ulm_answer_fn answer, void *ctx) {
    m->answer = answer;
    m->answer_ctx = ctx;
}

bool ulm_hello(ulm_t *m, const char *json) { return put(m, 0, ULF_HELLO, (const uint8_t *)json, strlen(json)); }

int ulm_open(ulm_t *m) {
    for (int s = 0; s < ULM_STREAMS; s++) {
        ulm_stream_t *st = &m->streams[s];
        if (st->state != ULM_FREE && st->state != ULM_CLOSED) continue;
        memset(st, 0, sizeof *st);
        st->id = m->next_id;
        m->next_id = (uint8_t)(m->next_id == 255 ? 1 : m->next_id + 1);
        if (!put(m, st->id, ULF_OPEN, (const uint8_t *)m->target, strlen(m->target))) return -1;
        st->state = ULM_OPENING;
        return s;
    }
    return -1;
}

ulm_state_t ulm_state(const ulm_t *m, int s) { return s < 0 || s >= ULM_STREAMS ? ULM_FREE : m->streams[s].state; }

bool ulm_send(ulm_t *m, int s, const uint8_t *data, size_t n) {
    if (ulm_state(m, s) != ULM_OPEN) return false;   // nothing before the app accepted the stream
    for (size_t i = 0; i < n; i += ULF_MAX_PAYLOAD) {
        size_t k = n - i < ULF_MAX_PAYLOAD ? n - i : ULF_MAX_PAYLOAD;
        if (!put(m, m->streams[s].id, ULF_DATA, data + i, k)) return false;
    }
    return true;
}

size_t ulm_take(ulm_t *m, int s, uint8_t *out, size_t cap) {
    if (s < 0 || s >= ULM_STREAMS) return 0;
    ulm_stream_t *st = &m->streams[s];
    size_t n = st->len < cap ? st->len : cap;
    for (size_t i = 0; i < n; i++) out[i] = st->ring[(st->head + i) % ULM_RING];
    st->head = (st->head + n) % ULM_RING;
    st->len -= n;
    return n;
}

static void end(ulm_stream_t *st, const char *why) {
    st->state = ULM_CLOSED;
    strncpy(st->why, why, sizeof st->why - 1);
}

void ulm_close(ulm_t *m, int s) {
    if (s < 0 || s >= ULM_STREAMS) return;
    ulm_stream_t *st = &m->streams[s];
    if (st->state == ULM_OPENING || st->state == ULM_OPEN) put(m, st->id, ULF_CLOSE, NULL, 0);
    memset(st, 0, sizeof *st);
}

// The stream the board opened under [id], or NULL: a frame for any other is not this board's
static ulm_stream_t *opened(ulm_t *m, uint8_t id) {
    if (id == 0) return NULL;
    for (int s = 0; s < ULM_STREAMS; s++) {
        ulm_stream_t *st = &m->streams[s];
        if (st->id == id && (st->state == ULM_OPENING || st->state == ULM_OPEN)) return st;
    }
    return NULL;
}

static void apply(ulm_t *m, const ulf_frame_t *f) {
    if (f->stream == 0 && f->kind == ULF_CHALLENGE) {
        static char answer[ULF_MAX_PAYLOAD];
        size_t k = m->answer ? m->answer(m->answer_ctx, f->payload, f->len, answer, sizeof answer) : 0;
        if (k > 0 && k <= sizeof answer) put(m, 0, ULF_PROOF, (const uint8_t *)answer, k);
        return;
    }
    ulm_stream_t *st = opened(m, f->stream);
    if (!st) return;   // a hello, an open, or anything for a stream the board did not open: ignored
    switch (f->kind) {
    case ULF_ACCEPTED:
        if (st->state == ULM_OPENING) st->state = ULM_OPEN;
        break;
    case ULF_DATA:
        if (st->state != ULM_OPEN) break;   // nothing is taken before the stream was accepted
        if (st->len + f->len > ULM_RING) {  // the ring would overflow: the stream ends, never silently cut
            end(st, "overflow");
            put(m, st->id, ULF_ERROR, (const uint8_t *)"overflow", 8);
            break;
        }
        for (size_t i = 0; i < f->len; i++) st->ring[(st->head + st->len + i) % ULM_RING] = f->payload[i];
        st->len += f->len;
        break;
    case ULF_CLOSE:
        end(st, "");
        break;
    case ULF_ERROR: {
        char why[32] = {0};
        memcpy(why, f->payload, f->len < sizeof why - 1 ? f->len : sizeof why - 1);
        end(st, why);
        break;
    }
    default:   // a hello, an open or a proof from the app is not the app's to send
        break;
    }
}

void ulm_feed(ulm_t *m, const uint8_t *data, size_t n) {
    static ulf_frame_t f;
    for (size_t i = 0; i < n; i++) {
        uint8_t b = data[i];
        if (b != 0) {
            if (m->in_dropping) continue;
            if (m->in_len == sizeof m->in) { m->in_dropping = true; m->in_len = 0; continue; }   // longer than any frame
            m->in[m->in_len++] = b;
            continue;
        }
        if (!m->in_dropping && m->in_len && ulf_decode(m->in, m->in_len, &f) == ULF_OK) apply(m, &f);
        m->in_len = 0;
        m->in_dropping = false;
    }
}
