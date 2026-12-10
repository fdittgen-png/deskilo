// SPDX-License-Identifier: AGPL-3.0-or-later
// #4519 -- mbedTLS's one-shot SHA-256 for the host tests (FIPS 180-4; [is224] must be 0).
#pragma once
#include <stddef.h>
int mbedtls_sha256(const unsigned char *input, size_t ilen, unsigned char output[32], int is224);
