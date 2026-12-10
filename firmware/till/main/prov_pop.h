// SPDX-License-Identifier: AGPL-3.0-or-later
// #4466 -- the proof of possession of a board's local setup link (Wi-Fi provisioning, Security 2: the SRP6a password).
// A new one at every start, shown only in the board's own QR code (`p=`), so only a phone that scanned the screen can open
// the link. It is not the board's secret, and it is never kept or traced. Pure: the host tests use it.
#pragma once
#include <stdint.h>

#define PROV_POP_LEN 12   // 12 symbols of 31: about 59 bits

// [raw] (8 random bytes) as the proof's text: lower-case letters and digits without 0, 1, i, l or o.
void prov_pop_make(const uint8_t raw[8], char out[PROV_POP_LEN + 1]);
