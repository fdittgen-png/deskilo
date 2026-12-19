// SPDX-License-Identifier: AGPL-3.0-or-later
// #4906 -- the frames a board without Wi-Fi exchanges with the app on the computer it is plugged into. A frame is
// [version][stream][kind][length, 2 bytes big-endian][payload][CRC-16/CCITT-FALSE of all before it, 2 bytes], sent
// COBS-encoded and ended by one 0x00, so a reader finds the next frame after any lost byte. The same format is read by
// the app (lib/core/devices/usb_link_frame.dart); test/fixtures/usb_link_frames.json holds the vectors both pass.
#pragma once
#include <stddef.h>
#include <stdint.h>

#define ULF_VERSION 1
#define ULF_MAX_PAYLOAD 1024
#define ULF_HEADER 5
#define ULF_MAX_BODY (ULF_HEADER + ULF_MAX_PAYLOAD + 2)
// COBS adds one byte per 254 and one at the start; the delimiter one more
#define ULF_MAX_WIRE (ULF_MAX_BODY + ULF_MAX_BODY / 254 + 2)

// ULF_ACCEPTED: the app opened the stream the board asked for; the board sends on a stream only after it
// ULF_CHALLENGE / ULF_PROOF (stream 0): the app asks the board to prove it is the board of the QR scanned, and the board
// answers (usb_link_proof.h)
typedef enum {
    ULF_HELLO = 0, ULF_OPEN = 1, ULF_DATA = 2, ULF_CLOSE = 3, ULF_ERROR = 4, ULF_ACCEPTED = 5, ULF_CHALLENGE = 6, ULF_PROOF = 7
} ulf_kind_t;

typedef enum { ULF_OK = 0, ULF_E_COBS = -1, ULF_E_LENGTH = -2, ULF_E_CRC = -3, ULF_E_VERSION = -4, ULF_E_KIND = -5 } ulf_result_t;

typedef struct {
    uint8_t stream;
    ulf_kind_t kind;
    uint16_t len;
    uint8_t payload[ULF_MAX_PAYLOAD];
} ulf_frame_t;

uint16_t ulf_crc16(const uint8_t *data, size_t n);
// [f] as it goes on the cable, its 0x00 included, into [out]; the number of bytes, or 0 when [cap] is too small or the
// payload too long.
size_t ulf_encode(const ulf_frame_t *f, uint8_t *out, size_t cap);
// One frame from [in] ([n] bytes between two delimiters, the 0x00 not included) into [out].
ulf_result_t ulf_decode(const uint8_t *in, size_t n, ulf_frame_t *out);
