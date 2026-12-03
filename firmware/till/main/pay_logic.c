// SPDX-License-Identifier: AGPL-3.0-or-later
#include "pay_logic.h"
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "cJSON.h"

bool pay_minor_from_json(const void *item, int64_t *out) {
    const cJSON *v = (const cJSON *)item;
    if (cJSON_IsString(v)) {
        const char *t = v->valuestring;
        // digits only, an optional leading minus, no leading zero, no sign on zero: spaces, '+', exponents and fractions are refused
        if (!t[0] || (t[0] == '0' && t[1]) || (t[0] == '-' && (t[1] == '0' || !t[1]))) return false;
        for (const char *c = t[0] == '-' ? t + 1 : t; *c; c++) if (*c < '0' || *c > '9') return false;
        errno = 0;
        char *end;
        long long n = strtoll(t, &end, 10);
        if (errno || *end) return false;
        *out = n;
        return true;
    }
    if (cJSON_IsNumber(v)) {   // only while the number is an exact integer
        double d = v->valuedouble;
        if (d > 9007199254740991.0 || d < -9007199254740991.0 || d != (double)(long long)d) return false;
        *out = (long long)d;
        return true;
    }
    return false;
}

static bool same(const cJSON *v, const char *want) { return cJSON_IsString(v) && want && !strcmp(v->valuestring, want); }

bool pay_scope_ok(const void *result, const pay_scope_t *want, char *why, int cap) {
    const cJSON *r = result, *s = cJSON_GetObjectItemCaseSensitive(r, "scope");
    const char *bad = NULL;
    const bool receipt = want->receipt_id && want->receipt_id[0];
    if (!cJSON_IsObject(s)) bad = "scope";
    else if (!same(cJSON_GetObjectItemCaseSensitive(s, "workspace_id"), want->workspace)) bad = "workspace";
    else if (!same(cJSON_GetObjectItemCaseSensitive(s, "device_id"), want->device)) bad = "device";
    else if (!same(cJSON_GetObjectItemCaseSensitive(s, "request_id"), want->request_id)) bad = "request";
    else {
        const cJSON *sr = cJSON_GetObjectItemCaseSensitive(s, "receipt_id"), *rv = cJSON_GetObjectItemCaseSensitive(s, "expected_revision");
        int64_t n = 0;
        if (receipt ? !same(sr, want->receipt_id) || !same(cJSON_GetObjectItemCaseSensitive(r, "receipt_id"), want->receipt_id) : !cJSON_IsNull(sr)) bad = "receipt";
        else if (want->revision < 0 ? !cJSON_IsNull(rv) : !(pay_minor_from_json(rv, &n) && n == want->revision)) bad = "revision";
        else if (want->currency && !same(cJSON_GetObjectItemCaseSensitive(r, "currency"), want->currency)) bad = "currency";
    }
    if (bad && why) snprintf(why, cap, "%s", bad);
    return !bad;
}

pay_result_t pay_classify(int status, const char *body, const pay_scope_t *want, char *number, int number_cap, char *why, int cap) {
    cJSON *j = body ? cJSON_Parse(body) : NULL;
    pay_result_t r = PAY_UNCERTAIN;
    if (status == 200 && j && cJSON_IsObject(j)) {
        const cJSON *n = cJSON_GetObjectItem(j, "number");
        // a success is proven only by this payment's own answer: its scope, receipt and currency, with the receipt's number
        if (!cJSON_IsString(n) || !n->valuestring[0]) snprintf(why, cap, "answer without this receipt's number");
        else {
            char bad[16];
            if (pay_scope_ok(j, want, bad, sizeof bad)) {
                snprintf(number, number_cap, "%s", n->valuestring);
                r = PAY_DONE;
            } else snprintf(why, cap, "answer for another %s", bad);
        }
    } else if (status >= 400 && status < 500 && j) {
        // a business refusal (DK...) is raised before the server commits: rolled back, nothing paid. A 401 (the session ran
        // out) or any 4xx without such a code proves nothing.
        const cJSON *code = cJSON_GetObjectItem(j, "code"), *msg = cJSON_GetObjectItem(j, "message");
        if (cJSON_IsString(code) && !strncmp(code->valuestring, "DK", 2)) {
            snprintf(why, cap, "%s %.70s", code->valuestring, cJSON_IsString(msg) ? msg->valuestring : "");
            r = PAY_REFUSED;
        } else snprintf(why, cap, "no proof (%d)", status);
    } else if (status < 0) snprintf(why, cap, "no answer");
    else snprintf(why, cap, "no proof (%d)", status);
    cJSON_Delete(j);
    return r;
}

bool pay_cash_enough(int64_t due, int64_t given, int64_t *change) {
    if (due <= 0 || given < due) return false;
    *change = given - due;
    return true;
}

pay_result_t pay_run(const void *attempt, pay_save_fn save, pay_send_fn send, char *number, int number_cap, char *why, int why_cap) {
    if (save(attempt) != 0) {
        snprintf(why, why_cap, "the attempt could not be stored");
        return PAY_NOT_STARTED;
    }
    return send(attempt, number, number_cap, why, why_cap);
}
