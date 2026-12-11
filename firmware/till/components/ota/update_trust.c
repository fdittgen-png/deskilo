// SPDX-License-Identifier: AGPL-3.0-or-later
#include "update_trust.h"

#include <string.h>

#include "mbedtls/md.h"
#include "mbedtls/pk.h"
#include "mbedtls/sha256.h"

bool update_trust_verify(const trust_key_t *keys, int n, const char *key_id, const uint8_t *msg, size_t len,
                         const uint8_t *sig, size_t sig_len) {
    if (!keys || n <= 0 || !key_id || !msg || !sig || sig_len == 0) return false;
    const trust_key_t *k = NULL;
    for (int i = 0; i < n; i++)
        if (keys[i].key_id && !strcmp(keys[i].key_id, key_id)) { k = &keys[i]; break; }
    if (!k || !k->pem) return false;
    unsigned char hash[32];
    if (mbedtls_sha256(msg, len, hash, 0) != 0) return false;
    mbedtls_pk_context pk;
    mbedtls_pk_init(&pk);
    bool ok = mbedtls_pk_parse_public_key(&pk, (const unsigned char *)k->pem, strlen(k->pem) + 1) == 0 &&
              mbedtls_pk_can_do(&pk, MBEDTLS_PK_ECDSA) &&
              mbedtls_pk_verify(&pk, MBEDTLS_MD_SHA256, hash, sizeof hash, sig, sig_len) == 0;
    mbedtls_pk_free(&pk);
    return ok;
}

int update_trust_ids(const trust_key_t *keys, int n, const char **out, int cap) {
    int m = 0;
    for (int i = 0; i < n && m + 1 < cap; i++) out[m++] = keys[i].key_id;
    if (cap > 0) out[m] = NULL;
    return m;
}
