// SPDX-License-Identifier: AGPL-3.0-or-later
// The board's hello on its USB link, against the vectors the app reads too (test/fixtures/usb_link_hello.json): each
// hello is the vector's to the byte; its link's names; a hello that does not fit is not written, never cut.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "cJSON.h"
#include "usb_link_hello.h"

static int failed;
#define CHECK(c, ...) do { if (!(c)) { failed++; printf("FAIL: "); printf(__VA_ARGS__); printf("\n"); } } while (0)

static const char *opt(const cJSON *o, const char *k) {
    const cJSON *v = cJSON_GetObjectItem(o, k);
    return cJSON_IsString(v) ? v->valuestring : NULL;
}

static char *slurp(const char *path) {
    FILE *f = fopen(path, "rb");
    if (!f) return NULL;
    fseek(f, 0, SEEK_END);
    long n = ftell(f);
    fseek(f, 0, SEEK_SET);
    char *s = malloc((size_t)n + 1);
    if (s && fread(s, 1, (size_t)n, f) != (size_t)n) { free(s); s = NULL; }
    if (s) s[n] = 0;
    fclose(f);
    return s;
}

int main(int argc, char **argv) {
    if (argc < 2) { printf("usage: usb_link_hello_test <usb_link_hello.json>\n"); return 2; }
    char *text = slurp(argv[1]);
    cJSON *root = text ? cJSON_Parse(text) : NULL;
    if (!root) { printf("FAIL: the vectors cannot be read\n"); return 1; }
    int n = 0;
    const cJSON *c;
    cJSON_ArrayForEach(c, cJSON_GetObjectItem(root, "cases")) {
        const cJSON *rev = cJSON_GetObjectItem(c, "rev");
        ulh_t h = {.id = opt(c, "id"), .fw = opt(c, "fw"), .link = opt(c, "link"), .role = opt(c, "role"),
                   .rev = cJSON_IsNumber(rev) ? rev->valueint : 0};
        char out[192];
        size_t len = ulh_write(&h, out, sizeof out);
        const char *want = opt(c, "hello");
        if (!want[0]) CHECK(len == 0, "%s: a hello was written: %s", opt(c, "name"), out);
        else CHECK(len == strlen(want) && !strcmp(out, want), "%s: %s, not %s", opt(c, "name"), len ? out : "(none)", want);
        n++;
    }
    CHECK(n == 5, "%d vectors read", n);

    // the link's names, as the app reads them
    CHECK(!strcmp(ulh_link_name(LINK_ENROLL), "enroll"), "enroll");
    CHECK(!strcmp(ulh_link_name(LINK_PENDING), "pending"), "pending");
    CHECK(!strcmp(ulh_link_name(LINK_ASKING), "asking"), "asking");
    CHECK(!strcmp(ulh_link_name(LINK_SELLING), "selling"), "selling");

    // a hello that does not fit is not written at all, never cut
    ulh_t ready = {.id = "a2fa6c72-0000-4000-8000-00000000000a", .fw = "1.5.0", .link = "selling", .role = "till", .rev = 12};
    char small[64];
    CHECK(ulh_write(&ready, small, sizeof small) == 0, "a hello past its buffer was written");
    char whole[192];
    size_t len = ulh_write(&ready, whole, sizeof whole);
    for (size_t cap = 1; cap <= len; cap++) {
        char cut[192];
        CHECK(ulh_write(&ready, cut, cap) == 0, "a hello was cut at %zu", cap);
    }
    char exact[192];
    CHECK(ulh_write(&ready, exact, len + 1) == len, "the hello does not fit its own length");
    // a negative revision reads as none
    ulh_t negative = {.id = "b1", .role = "tag", .rev = -3};
    char neg[96];
    ulh_write(&negative, neg, sizeof neg);
    CHECK(!strcmp(neg, "{\"id\":\"b1\",\"ready\":{\"role\":\"tag\",\"rev\":0}}"), "negative revision: %s", neg);
    // no id: no hello
    ulh_t none = {.fw = "1.5.0"};
    CHECK(ulh_write(&none, neg, sizeof neg) == 0, "a hello without an id");

    cJSON_Delete(root);
    free(text);
    if (failed) { printf("%d failed\n", failed); return 1; }
    printf("usb_link_hello: all passed\n");
    return 0;
}
