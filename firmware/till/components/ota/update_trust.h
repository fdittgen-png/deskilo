// SPDX-License-Identifier: AGPL-3.0-or-later
// #4460 (E09) -- whose signature an update's manifest must carry. The board trusts the public keys of its trust list only
// (update_trust_list.c, generated at build time). A development build may hold the development key
// (CONFIG_DESKILO_OTA_DEV_TRUST); any other build holds none and so refuses every update until a release key exists. The
// signature is ECDSA P-256 over SHA-256 of the manifest's bytes exactly as received (tools/package_release.py), DER encoded.
// mbedTLS only: the host tests use it.
#pragma once
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

typedef struct {
    const char *key_id;   // the id a manifest names (update_manifest_t.key_id)
    const char *pem;      // the public key, PEM
} trust_key_t;

// The build's trust list: [*n] keys (0 in a build without the development switch).
const trust_key_t *update_trust_keys(int *n);

// True when [sig] is the signature of [msg] by the key of [keys] whose id is [key_id]; false for an unknown id, an empty
// list, a key that does not parse or a signature that does not verify.
bool update_trust_verify(const trust_key_t *keys, int n, const char *key_id, const uint8_t *msg, size_t len,
                         const uint8_t *sig, size_t sig_len);

// The ids of [keys] as update_board_t.keys expects them, NULL-ended, into [out] of [cap] (cap >= n + 1); the count.
int update_trust_ids(const trust_key_t *keys, int n, const char **out, int cap);
