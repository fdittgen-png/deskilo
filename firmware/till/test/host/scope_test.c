// SPDX-License-Identifier: AGPL-3.0-or-later
// #4454 terminal_response_scope as the board reads it (main/pay_logic.c), from the contract's scope_cases.json (the file the
// edge adapter's tests read too):
//   adapter  -- every scope the adapter writes for a call is taken as that call's own answer
//   finalize -- a payment is done only for its own answer: another workspace, board, request, receipt, revision or
//               currency, or no scope at all, stays uncertain and never unlocks the next customer
//   draft    -- a draft answer for anything but the basket the board sent is not taken, so it never unlocks Pay
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "cJSON.h"
#include "pay_logic.h"

static int failed, passed;
#define CHECK(cond, what) do { if (cond) passed++; else { failed++; printf("FAIL %s:%d %s\n", __FILE__, __LINE__, what); } } while (0)

static cJSON *load(const char *path) {
    FILE *f = fopen(path, "rb");
    if (!f) return NULL;
    static char text[65536];
    size_t n = fread(text, 1, sizeof text - 1, f);
    fclose(f);
    text[n] = 0;
    return cJSON_Parse(text);
}

static const char *s(const cJSON *o, const char *k) {
    const cJSON *v = cJSON_GetObjectItemCaseSensitive(o, k);
    return cJSON_IsString(v) ? v->valuestring : NULL;
}

static int n(const cJSON *o, const char *k) {
    const cJSON *v = cJSON_GetObjectItemCaseSensitive(o, k);
    return cJSON_IsNumber(v) ? v->valueint : -1;
}

static pay_result_t classify(const cJSON *answer, const pay_scope_t *want) {
    char *body = cJSON_PrintUnformatted(answer), number[32] = "", why[96] = "";
    pay_result_t r = pay_classify(200, body, want, number, sizeof number, why, sizeof why);
    cJSON_free(body);
    return r;
}

int main(int argc, char **argv) {
    const char *dir = argc > 1 ? argv[1] : "contracts/embedded_till/v1/fixtures";
    char path[512];
    snprintf(path, sizeof path, "%s/scope_cases.json", dir);
    cJSON *doc = load(path);
    CHECK(doc != NULL, "scope_cases.json is readable");
    if (!doc) return 1;
    const cJSON *board = cJSON_GetObjectItem(doc, "board"), *c;
    const char *ws = s(board, "workspace_id"), *dev = s(board, "device_id");

    cJSON_ArrayForEach(c, cJSON_GetObjectItem(doc, "adapter")) {
        const cJSON *args = cJSON_GetObjectItem(c, "args");
        const char *op = s(c, "op");
        pay_scope_t want = {ws, dev, s(args, "request_id"), s(args, "receipt_id"), n(args, "expected_revision"), NULL};
        cJSON *answer = cJSON_CreateObject();
        cJSON_AddStringToObject(answer, "receipt_id", want.receipt_id ? want.receipt_id : "88888888-8888-4888-8888-888888888888");
        cJSON_AddStringToObject(answer, "number", "T-1");
        cJSON_AddStringToObject(answer, "currency", "EUR");
        cJSON_AddItemToObject(answer, "scope", cJSON_Duplicate(cJSON_GetObjectItem(c, "scope"), true));
        if (!strcmp(op, "finalize")) {
            want.currency = "EUR";
            CHECK(classify(answer, &want) == PAY_DONE, s(c, "name"));
        } else CHECK(pay_scope_ok(answer, &want, NULL, 0), s(c, "name"));
        cJSON_Delete(answer);
    }

    const cJSON *fin = cJSON_GetObjectItem(doc, "finalize"), *fw = cJSON_GetObjectItem(fin, "want");
    const pay_scope_t want = {ws, dev, s(fw, "request_id"), s(fw, "receipt_id"), n(fw, "revision"), s(fw, "currency")};
    int k = 0;
    cJSON_ArrayForEach(c, cJSON_GetObjectItem(fin, "cases")) {
        pay_result_t r = classify(cJSON_GetObjectItem(c, "answer"), &want);
        const char *got = r == PAY_DONE ? "done" : r == PAY_UNCERTAIN ? "uncertain" : "refused";
        if (strcmp(got, s(c, "expect"))) printf("  %s: %s, the contract says %s\n", s(c, "name"), got, s(c, "expect"));
        CHECK(!strcmp(got, s(c, "expect")), s(c, "name"));
        k++;
    }
    CHECK(k > 1, "the fixture names finalize cases");

    cJSON_ArrayForEach(c, cJSON_GetObjectItem(doc, "draft")) {
        const cJSON *w = cJSON_GetObjectItem(c, "want");
        const pay_scope_t dw = {ws, dev, s(w, "request_id"), s(w, "receipt_id"), n(w, "revision"), NULL};
        char why[96] = "";
        bool ok = pay_scope_ok(cJSON_GetObjectItem(c, "answer"), &dw, why, sizeof why);
        CHECK(ok == !strcmp(s(c, "expect"), "accept"), s(c, "name"));
        CHECK(ok || why[0], "and says what differs");
    }
    cJSON_Delete(doc);
    printf("scope: %d passed, %d failed\n", passed, failed);
    return failed ? 1 : 0;
}
