// SPDX-License-Identifier: AGPL-3.0-or-later
// #4474 -- the board's own identity: a device id and a 256-bit secret made once, at the first start, from the hardware
// random source, and kept in the `attempts` partition, which re-provisioning never rewrites. The pairing code carries the
// id, the SHA-256 of the secret (which the server's code is bound to, #4454) and its short fingerprint, never the secret.
#pragma once
#include <stdbool.h>
#include "esp_err.h"

typedef struct {
    char id[37];        // a UUID v4
    char fingerprint[10]; // "AB12-CD34": the first four bytes of SHA-256(secret), to compare by eye
    char secret_hash[65]; // SHA-256(secret), lower-case hex: what the board's connection code is bound to (#4454)
} device_t;

// Reads the identity, making it on the first start; ESP_OK with [out] filled.
esp_err_t device_identity(device_t *out);
// #4519 -- the secret as the board presents it to Deskilo (64 lower-case hex) into [out]; never shown, never traced.
esp_err_t device_secret_hex(char out[65]);
// #4466 -- the factory reset: the id and the secret are wiped, so the next start makes a new identity and shows a new
// code; the server refuses the old one's enrollment. Nothing else of the `attempts` partition (a payment kept) is touched.
esp_err_t device_forget(void);
// #4466 -- the readable code of this board (XXXXX-XXXXX, readable_code.h): its short id, [profile] and the first 10
// bits of its fingerprint; [out] holds READABLE_CODE_LEN.
void device_readable_code(const device_t *d, int profile, char *out);

// The room the pairing code's text takes, its end included: the fixed parts (103 characters), the longest board profile
// key (24), the firmware's version as the app description holds it (up to 31), the secret's 64-character hash and
// (#4734) the QR's one-time value with its name (35) and (#4466) the setup link's proof with its name (15) come to 272;
// every buffer that carries the text is this long, or the
// hash is cut and the app refuses the QR (it needs the whole hash to bind the board's connection code to it).
#define PAIRING_PAYLOAD_LEN 288

// The text of the pairing code for this board (deskilo-device:v1?...), into [out]. #4734: [nonce], when not empty, is
// the one-time value (32 lower-case hex) a board without a keypad draws each time it shows its QR (`n=`): the code made
// from this QR names it, and the board claims that code by presenting it with its secret.
// #4466: [pop], when not empty, is the proof of possession of the board's local setup link (`p=`, last).
void device_pairing_payload(const device_t *d, const char *board_profile, const char *firmware, const char *nonce,
                            const char *pop, char *out, int cap);
