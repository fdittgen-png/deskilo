// SPDX-License-Identifier: AGPL-3.0-or-later
// #4906 -- the frames of the USB link (usb_link_frame.h).
#include "usb_link_frame.h"

#include <string.h>

uint16_t ulf_crc16(const uint8_t *data, size_t n) {
    uint16_t c = 0xFFFF;
    for (size_t i = 0; i < n; i++) {
        c ^= (uint16_t)(data[i] << 8);
        for (int b = 0; b < 8; b++) c = (c & 0x8000) ? (uint16_t)((c << 1) ^ 0x1021) : (uint16_t)(c << 1);
    }
    return c;
}

// [n] bytes of [in] COBS-encoded into [out]; the encoded length, or 0 when [cap] is too small
static size_t cobs_encode(const uint8_t *in, size_t n, uint8_t *out, size_t cap) {
    if (cap < 1) return 0;
    size_t code_at = 0, o = 1;
    uint8_t code = 1;
    for (size_t i = 0; i < n; i++) {
        if (in[i] == 0) {
            out[code_at] = code;
            if (o >= cap) return 0;
            code_at = o++;
            code = 1;
        } else {
            if (o >= cap) return 0;
            out[o++] = in[i];
            if (++code == 0xFF) {
                out[code_at] = code;
                if (o >= cap) return 0;
                code_at = o++;
                code = 1;
            }
        }
    }
    out[code_at] = code;
    return o;
}

// [n] COBS bytes of [in] decoded into [out]; the decoded length, or -1 when they are not COBS or do not fit [cap]
static long cobs_decode(const uint8_t *in, size_t n, uint8_t *out, size_t cap) {
    size_t i = 0, o = 0;
    while (i < n) {
        uint8_t code = in[i++];
        if (code == 0 || i + code - 1 > n) return -1;
        for (uint8_t k = 1; k < code; k++) {
            if (in[i] == 0 || o >= cap) return -1;
            out[o++] = in[i++];
        }
        if (code != 0xFF && i < n) {
            if (o >= cap) return -1;
            out[o++] = 0;
        }
    }
    return (long)o;
}

size_t ulf_encode(const ulf_frame_t *f, uint8_t *out, size_t cap) {
    if (f->len > ULF_MAX_PAYLOAD) return 0;
    uint8_t body[ULF_MAX_BODY];
    body[0] = ULF_VERSION;
    body[1] = f->stream;
    body[2] = (uint8_t)f->kind;
    body[3] = (uint8_t)(f->len >> 8);
    body[4] = (uint8_t)(f->len & 0xFF);
    memcpy(body + ULF_HEADER, f->payload, f->len);
    uint16_t c = ulf_crc16(body, ULF_HEADER + (size_t)f->len);
    body[ULF_HEADER + f->len] = (uint8_t)(c >> 8);
    body[ULF_HEADER + f->len + 1] = (uint8_t)(c & 0xFF);
    size_t w = cobs_encode(body, ULF_HEADER + (size_t)f->len + 2, out, cap);
    if (w == 0 || w >= cap) return 0;
    out[w] = 0;
    return w + 1;
}

ulf_result_t ulf_decode(const uint8_t *in, size_t n, ulf_frame_t *out) {
    // room past the largest frame, so a frame that is too long is said to be too long, not unreadable
    uint8_t body[ULF_MAX_BODY + 16];
    long b = cobs_decode(in, n, body, sizeof body);
    if (b < 0) return ULF_E_COBS;
    if (b < ULF_HEADER + 2) return ULF_E_LENGTH;
    size_t len = ((size_t)body[3] << 8) | body[4];
    if (len > ULF_MAX_PAYLOAD || (size_t)b != ULF_HEADER + len + 2) return ULF_E_LENGTH;
    uint16_t c = (uint16_t)((body[ULF_HEADER + len] << 8) | body[ULF_HEADER + len + 1]);
    if (c != ulf_crc16(body, ULF_HEADER + len)) return ULF_E_CRC;
    if (body[0] != ULF_VERSION) return ULF_E_VERSION;
    if (body[2] > ULF_ACCEPTED) return ULF_E_KIND;
    out->stream = body[1];
    out->kind = (ulf_kind_t)body[2];
    out->len = (uint16_t)len;
    memcpy(out->payload, body + ULF_HEADER, len);
    return ULF_OK;
}
