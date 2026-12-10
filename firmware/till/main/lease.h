// SPDX-License-Identifier: AGPL-3.0-or-later
// #4519 (E05) -- the cashier's lease token: 32 random bytes as 64 lower-case hex, made anew for each request for a
// cashier and kept in memory only. The server is given its SHA-256 (operator.request) and later the token itself with
// each command; nothing here writes it to flash or to a trace. No ESP-IDF in here beyond SHA-256: the host tests use it.
#pragma once

typedef struct {
    char token[65];   // what `command` presents as lease_token
    char hash[65];    // SHA-256 of the token's 64 characters, lower-case hex: what operator.request presents
} lease_t;

// A new lease from [raw] (the hardware random source's 32 bytes, which the caller wipes).
void lease_new(lease_t *l, const unsigned char raw[32]);
// No lease: the token and its hash are wiped.
void lease_forget(lease_t *l);
