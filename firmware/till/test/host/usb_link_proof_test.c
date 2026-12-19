// SPDX-License-Identifier: AGPL-3.0-or-later
// #5124 -- the board's answer to the app's challenge, against the vectors the app checks too
// (test/fixtures/usb_link_proof.json): each answer is the vector's to the byte; a challenge too short or too long, a hash
// that is not one, an id or host JSON would have to escape and a buffer too small are not answered. Through the mux: a
// challenge on stream 0 is answered on stream 0 once; one on another stream, or to a link given no answer, is not.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "cJSON.h"
#include "usb_link_mux.h"
#include "usb_link_proof.h"

static int failed;
#define CHECK(c, ...) do { if (!(c)) { failed++; printf("FAIL: "); printf(__VA_ARGS__); printf("\n"); } } while (0)

static size_t unhex(const char *h, uint8_t *out, size_t cap) {
    size_t n = strlen(h) / 2;
    if (n > cap) return 0;
    for (size_t i = 0; i < n; i++) { unsigned v; sscanf(h + 2 * i, "%2x", &v); out[i] = (uint8_t)v; }
    return n;
}

static const char *str(const cJSON *o, const char *k) { return cJSON_GetObjectItem(o, k)->valuestring; }

// what the board wrote to the cable
static uint8_t cable[1 << 14];
static size_t cable_len;
static bool to_cable(void *ctx, const uint8_t *d, size_t n) {
    (void)ctx;
    if (cable_len + n > sizeof cable) return false;
    memcpy(cable + cable_len, d, n);
    cable_len += n;
    return true;
}

static int frames(size_t from, ulf_frame_t *out, int max) {
    int k = 0;
    size_t start = from;
    for (size_t i = from; i < cable_len && k < max; i++) {
        if (cable[i] != 0) continue;
        if (ulf_decode(cable + start, i - start, &out[k]) == ULF_OK) k++;
        start = i + 1;
    }
    return k;
}

static void app(ulm_t *m, uint8_t id, ulf_kind_t kind, const void *p, size_t n) {
    static ulf_frame_t f;
    static uint8_t wire[ULF_MAX_WIRE];
    f.stream = id;
    f.kind = kind;
    f.len = (uint16_t)n;
    if (n) memcpy(f.payload, p, n);
    ulm_feed(m, wire, ulf_encode(&f, wire, sizeof wire));
}

static const cJSON *board;   // the vector the mux's board answers as
static size_t answer(void *ctx, const uint8_t *c, size_t n, char *out, size_t cap) {
    (void)ctx;
    return ulp_answer(c, n, str(board, "id"), str(board, "host"), str(board, "secret_hash"), out, cap);
}

static ulm_t m;
static ulf_frame_t got[8];
static uint8_t challenge[256];
static char out[1024];

int main(int argc, char **argv) {
    if (argc < 2) { printf("usage: usb_link_proof_test <usb_link_proof.json>\n"); return 2; }
    FILE *fp = fopen(argv[1], "rb");
    if (!fp) { printf("cannot read %s\n", argv[1]); return 2; }
    fseek(fp, 0, SEEK_END); long size = ftell(fp); fseek(fp, 0, SEEK_SET);
    char *text = malloc((size_t)size + 1);
    fread(text, 1, (size_t)size, fp); text[size] = 0; fclose(fp);
    cJSON *root = cJSON_Parse(text);
    CHECK(cJSON_GetObjectItem(root, "min_challenge")->valueint == ULP_MIN_CHALLENGE, "the shortest challenge agrees");
    CHECK(cJSON_GetObjectItem(root, "max_challenge")->valueint == ULP_MAX_CHALLENGE, "the longest challenge agrees");

    const cJSON *v;
    cJSON_ArrayForEach(v, cJSON_GetObjectItem(root, "valid")) {
        size_t n = unhex(str(v, "challenge_hex"), challenge, sizeof challenge);
        size_t k = ulp_answer(challenge, n, str(v, "id"), str(v, "host"), str(v, "secret_hash"), out, sizeof out);
        CHECK(k == strlen(str(v, "answer")) && !strcmp(out, str(v, "answer")), "%s: the answer is the vector's", str(v, "name"));
        CHECK(ulp_answer(challenge, n, str(v, "id"), str(v, "host"), str(v, "secret_hash"), out, k) == 0,
              "%s: a buffer one byte too small holds no answer", str(v, "name"));
    }
    const cJSON *first = cJSON_GetArrayItem(cJSON_GetObjectItem(root, "valid"), 0);
    cJSON_ArrayForEach(v, cJSON_GetObjectItem(root, "unanswered")) {
        size_t n = unhex(str(v, "challenge_hex"), challenge, sizeof challenge);
        CHECK(ulp_answer(challenge, n, str(first, "id"), str(first, "host"), str(first, "secret_hash"), out, sizeof out) == 0,
              "%s: not answered", str(v, "name"));
    }
    size_t n = unhex(str(first, "challenge_hex"), challenge, sizeof challenge);
    char upper[65];
    snprintf(upper, sizeof upper, "%s", str(first, "secret_hash"));
    upper[0] = 'A';
    CHECK(ulp_answer(challenge, n, str(first, "id"), str(first, "host"), upper, out, sizeof out) == 0, "a hash in capitals is no hash");
    CHECK(ulp_answer(challenge, n, str(first, "id"), str(first, "host"), "ab12", out, sizeof out) == 0, "a short hash is no hash");
    CHECK(ulp_answer(challenge, n, "a\"b", str(first, "host"), str(first, "secret_hash"), out, sizeof out) == 0,
          "an id with a quote is not answered");
    CHECK(ulp_answer(challenge, n, str(first, "id"), "a\\b", str(first, "secret_hash"), out, sizeof out) == 0,
          "a host with a backslash is not answered");
    CHECK(ulp_answer(challenge, n, "", str(first, "host"), str(first, "secret_hash"), out, sizeof out) == 0, "no id, no answer");

    // through the mux: answered on stream 0, once per challenge, and only there
    ulm_init(&m, "ref.supabase.co:443", to_cable, NULL);
    app(&m, 0, ULF_CHALLENGE, challenge, n);
    CHECK(cable_len == 0, "a link given no answer answers nothing");
    board = first;
    ulm_on_challenge(&m, answer, NULL);
    app(&m, 0, ULF_CHALLENGE, challenge, n);
    int k = frames(0, got, 8);
    CHECK(k == 1 && got[0].stream == 0 && got[0].kind == ULF_PROOF, "one proof, on stream 0");
    CHECK(k == 1 && got[0].len == strlen(str(first, "answer")) && !memcmp(got[0].payload, str(first, "answer"), got[0].len),
          "the proof is the vector's answer");
    size_t mark = cable_len;
    app(&m, 1, ULF_CHALLENGE, challenge, n);
    CHECK(cable_len == mark, "a challenge on a stream is not answered");
    app(&m, 0, ULF_CHALLENGE, challenge, 8);
    CHECK(cable_len == mark, "a challenge too short is not answered");
    app(&m, 0, ULF_PROOF, "{}", 2);
    CHECK(cable_len == mark, "a proof from the app is ignored");

    cJSON_Delete(root);
    free(text);
    if (failed) { printf("%d failed\n", failed); return 1; }
    printf("usb_link_proof: all passed\n");
    return 0;
}
