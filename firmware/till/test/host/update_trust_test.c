// SPDX-License-Identifier: AGPL-3.0-or-later
// #4460 update_trust_test (components/ota/update_trust.c), with the board's own mbedTLS: a manifest signed by a trusted key
// verifies; a changed byte, another key under the trusted id, an unknown id, a cut signature and an empty trust list (a
// build without the development switch) are refused. The keys and the signature are made for the run only (run.sh).
// Run: ./run.sh (exit 0 = all passed).
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "update_trust.h"

static int failed, passed;
#define CHECK(cond, what) do { if (cond) passed++; else { failed++; printf("FAIL %s:%d %s\n", __FILE__, __LINE__, what); } } while (0)

static char *slurp(const char *path, size_t *len) {
    FILE *f = fopen(path, "rb");
    if (!f) { printf("cannot read %s\n", path); exit(2); }
    fseek(f, 0, SEEK_END);
    long n = ftell(f);
    fseek(f, 0, SEEK_SET);
    char *b = malloc((size_t)n + 1);
    if (fread(b, 1, (size_t)n, f) != (size_t)n) exit(2);
    b[n] = 0;
    fclose(f);
    if (len) *len = (size_t)n;
    return b;
}

int main(int argc, char **argv) {
    if (argc != 5) { printf("usage: %s manifest sig trusted.pub other.pub\n", argv[0]); return 2; }
    size_t mlen, slen;
    char *msg = slurp(argv[1], &mlen);
    uint8_t *sig = (uint8_t *)slurp(argv[2], &slen);
    char *pub = slurp(argv[3], NULL), *other = slurp(argv[4], NULL);
    const trust_key_t keys[] = {{"deskilo-dev-ci", pub}};
    const trust_key_t wrong[] = {{"deskilo-dev-ci", other}};

    CHECK(update_trust_verify(keys, 1, "deskilo-dev-ci", (uint8_t *)msg, mlen, sig, slen), "a trusted key's signature verifies");
    msg[mlen / 2] ^= 1;
    CHECK(!update_trust_verify(keys, 1, "deskilo-dev-ci", (uint8_t *)msg, mlen, sig, slen), "a changed byte is refused");
    msg[mlen / 2] ^= 1;
    CHECK(!update_trust_verify(wrong, 1, "deskilo-dev-ci", (uint8_t *)msg, mlen, sig, slen), "another key under the id is refused");
    CHECK(!update_trust_verify(keys, 1, "deskilo-rel-1", (uint8_t *)msg, mlen, sig, slen), "an id not in the list is refused");
    CHECK(!update_trust_verify(keys, 1, "deskilo-dev-ci", (uint8_t *)msg, mlen, sig, slen - 1), "a cut signature is refused");
    CHECK(!update_trust_verify(keys, 1, "deskilo-dev-ci", (uint8_t *)msg, mlen, sig, 0), "no signature is refused");
    CHECK(!update_trust_verify(NULL, 0, "deskilo-dev-ci", (uint8_t *)msg, mlen, sig, slen), "an empty trust list refuses everything");
    const trust_key_t bad[] = {{"deskilo-dev-ci", "-----BEGIN PUBLIC KEY-----\nAAAA\n-----END PUBLIC KEY-----\n"}};
    CHECK(!update_trust_verify(bad, 1, "deskilo-dev-ci", (uint8_t *)msg, mlen, sig, slen), "a key that does not parse refuses");

    const char *ids[3];
    CHECK(update_trust_ids(keys, 1, ids, 3) == 1 && !strcmp(ids[0], "deskilo-dev-ci") && ids[1] == NULL, "the ids, NULL-ended");
    CHECK(update_trust_ids(NULL, 0, ids, 3) == 0 && ids[0] == NULL, "no key: no id");

    printf("update_trust_test: %d passed, %d failed\n", passed, failed);
    return failed ? 1 : 0;
}
