// SPDX-License-Identifier: AGPL-3.0-or-later
// #4452 (E01A) terminal_money_boundary as the board reads amounts: every amount of the shared contract fixture
// (contracts/embedded_till/v1/fixtures/money_vectors.json), the file the app's Dart producer and the edge adapter read, goes
// through the board's own reader (pay_minor_from_json): a valid one is read exactly, every digit kept, and an invalid one is
// refused, never rounded or wrapped.
#include <inttypes.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "cJSON.h"
#include "pay_logic.h"

static int failures = 0;
#define CHECK(cond, ...) do { if (!(cond)) { failures++; printf("FAIL: " __VA_ARGS__); printf("\n"); } } while (0)

static char *slurp(const char *path) {
    FILE *f = fopen(path, "rb");
    if (!f) return NULL;
    fseek(f, 0, SEEK_END);
    long n = ftell(f);
    fseek(f, 0, SEEK_SET);
    char *buf = malloc((size_t)n + 1);
    if (fread(buf, 1, (size_t)n, f) != (size_t)n) { fclose(f); free(buf); return NULL; }
    buf[n] = '\0';
    fclose(f);
    return buf;
}

int main(int argc, char **argv) {
    char *text = slurp(argc > 1 ? argv[1] : "contracts/embedded_till/v1/fixtures/money_vectors.json");
    CHECK(text != NULL, "the contract's money fixture is readable");
    if (!text) return 1;
    cJSON *doc = cJSON_Parse(text);
    int cases = 0;
    const cJSON *a;
    cJSON_ArrayForEach(a, cJSON_GetObjectItem(doc, "amounts")) {
        const char *t = cJSON_GetObjectItem(a, "text")->valuestring;
        bool valid = cJSON_IsTrue(cJSON_GetObjectItem(a, "valid"));
        cJSON *s = cJSON_CreateString(t);
        int64_t v = 0;
        bool read = pay_minor_from_json(s, &v);
        CHECK(read == valid, "amount \"%s\": read %d, the contract says %d", t, read, valid);
        if (read && valid) {
            char back[24];
            snprintf(back, sizeof back, "%" PRId64, v);
            CHECK(!strcmp(back, t), "amount \"%s\" read back as %s", t, back);
        }
        cJSON_Delete(s);
        cases++;
    }
    CHECK(cases > 0, "the fixture names amounts");
    cJSON_Delete(doc);
    free(text);
    printf("contract: %d amounts, %d failures\n", cases, failures);
    return failures ? 1 : 0;
}
