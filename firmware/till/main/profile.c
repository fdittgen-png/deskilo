// SPDX-License-Identifier: AGPL-3.0-or-later
// #4452 -- a catalogue's profile (profile.h).
#include "profile.h"

#include <stdio.h>
#include <string.h>

#include "cJSON.h"

#define PROTOCOL_MAJOR 1

static const char *const IMPLEMENTED[] = {"basket", "quantity_keypad", "cash", "next_customer", "category_pages"};
// every capability the contract names; one not here is unknown to this board
static const char *const KNOWN[] = {"basket", "quantity_keypad", "cash", "next_customer", "category_pages",
                                    "till_session", "cash_movement", "drawer_command", "offline_cash"};

#define COUNT(a) ((int)(sizeof(a) / sizeof((a)[0])))

const char *const *profile_implemented(int *n_out) {
    *n_out = COUNT(IMPLEMENTED);
    return IMPLEMENTED;
}

static bool in(const char *s, const char *const *set, int n) {
    for (int i = 0; i < n; i++)
        if (!strcmp(s, set[i])) return true;
    return false;
}

static bool whole(const cJSON *v) { return cJSON_IsNumber(v) && v->valuedouble == (double)v->valueint; }

static bool refuse(profile_t *out, const char *code) {
    snprintf(out->refusal, sizeof out->refusal, "%s", code);
    return false;
}

bool profile_read(const cJSON *profile, profile_t *out) {
    memset(out, 0, sizeof *out);
    if (!profile || cJSON_IsNull(profile)) return true;
    const cJSON *p = cJSON_GetObjectItemCaseSensitive(profile, "protocol");
    const cJSON *major = cJSON_GetObjectItemCaseSensitive(p, "major"), *minor = cJSON_GetObjectItemCaseSensitive(p, "minor");
    if (!cJSON_IsObject(p) || !whole(major) || !whole(minor)) return refuse(out, "protocol_missing");
    if (major->valueint != PROTOCOL_MAJOR) return refuse(out, "protocol_major");
    const cJSON *req = cJSON_GetObjectItemCaseSensitive(profile, "capabilities_required"), *c;
    if (!cJSON_IsArray(req)) return refuse(out, "capabilities_missing");
    cJSON_ArrayForEach(c, req) {
        if (!cJSON_IsString(c) || !in(c->valuestring, KNOWN, COUNT(KNOWN))) return refuse(out, "capability_unknown");
        if (!in(c->valuestring, IMPLEMENTED, COUNT(IMPLEMENTED))) return refuse(out, "capability_not_implemented");
    }
    const cJSON *d = cJSON_GetObjectItemCaseSensitive(profile, "digest");
    if (cJSON_IsString(d) && strlen(d->valuestring) == PROFILE_DIGEST - 1) snprintf(out->digest, sizeof out->digest, "%s", d->valuestring);
    return true;
}

profile_step_t profile_step(const char *held, const char *read, bool idle) {
    if (held && read && held[0] && !strcmp(held, read)) return PROFILE_SAME;
    return idle ? PROFILE_APPLY : PROFILE_STAGE;
}
