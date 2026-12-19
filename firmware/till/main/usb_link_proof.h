// SPDX-License-Identifier: AGPL-3.0-or-later
// #5124 -- the board's answer to the app's challenge over its USB link. Before the app gives a code for a board it reads
// over the cable, it sends a one-time challenge; the board answers with its id, the host its streams go to, the challenge
// and HMAC-SHA256 over "deskilo-usb-proof-v1\n<challenge hex>\n<id>\n<host>", keyed with the 32 bytes of the SHA-256 of
// its secret: the hash its QR carries. The app checks the answer against the QR it scanned and its own installation
// (lib/core/devices/board_proof.dart); test/fixtures/usb_link_proof.json holds the vectors both pass. Pure C over
// mbedTLS, no allocation.
#pragma once
#include <stddef.h>
#include <stdint.h>

#define ULP_MIN_CHALLENGE 16
#define ULP_MAX_CHALLENGE 64

// The answer, as JSON ({"c":…,"id":…,"host":…,"mac":…}), into [out]; its length, or 0 when the challenge is shorter or
// longer than a challenge is, the hash is not 64 lower-case hex, the id or host holds a character JSON would escape,
// or [cap] is too small.
size_t ulp_answer(const uint8_t *challenge, size_t n, const char *id, const char *host, const char *secret_hash_hex,
                  char *out, size_t cap);
