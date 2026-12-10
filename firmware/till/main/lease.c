// SPDX-License-Identifier: AGPL-3.0-or-later
#include "lease.h"
#include <stdio.h>
#include <string.h>
#include "mbedtls/sha256.h"

void lease_new(lease_t *l, const unsigned char raw[32]) {
    unsigned char h[32];
    for (int i = 0; i < 32; i++) snprintf(l->token + 2 * i, 3, "%02x", raw[i]);
    mbedtls_sha256((const unsigned char *)l->token, 64, h, 0);
    for (int i = 0; i < 32; i++) snprintf(l->hash + 2 * i, 3, "%02x", h[i]);
}

void lease_forget(lease_t *l) { memset(l, 0, sizeof *l); }
