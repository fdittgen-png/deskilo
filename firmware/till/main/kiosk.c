// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4761 -- the kiosk's answer, read; see kiosk.h.
#include "kiosk.h"

#include <stdio.h>
#include <string.h>

#include "cJSON.h"
#include "text_copy.h"

// a name cut to the room the board keeps for it ends on a whole character (text_copy.c)
static void copy(char *dst, int cap, const cJSON *v) {
    if (cJSON_IsString(v)) utf8_copy(dst, cap, v->valuestring); else dst[0] = 0;
}

static bool hhmm(char out[6], const cJSON *v) {
    if (!cJSON_IsString(v) || strlen(v->valuestring) != 5 || v->valuestring[2] != ':') return false;
    memcpy(out, v->valuestring, 6);
    return true;
}

// "now" or "next": null for nothing, else an object with both times; anything else cannot be read
static bool range(const cJSON *v, bool *has, char from[6], char to[6]) {
    *has = false;
    if (cJSON_IsNull(v)) return true;
    if (!cJSON_IsObject(v)) return false;
    *has = hhmm(from, cJSON_GetObjectItem(v, "from")) && hhmm(to, cJSON_GetObjectItem(v, "to"));
    return *has;
}

static bool known_kind(const char *k) { return !strcmp(k, "office") || !strcmp(k, "desk") || !strcmp(k, "seat"); }

int kiosk_parse(const char *json, kiosk_t *out, char *why, int why_cap) {
    cJSON *j = cJSON_Parse(json ? json : "");
    int got = -1;
    if (!cJSON_IsObject(j)) {
        snprintf(why, why_cap, "unreadable");
    } else if (!cJSON_IsTrue(cJSON_GetObjectItem(j, "ok"))) {
        const cJSON *r = cJSON_GetObjectItem(j, "reason");
        snprintf(why, why_cap, "%s", cJSON_IsString(r) ? r->valuestring : "unreadable");
    } else {
        const cJSON *lv = cJSON_GetObjectItem(j, "level"), *ps = cJSON_GetObjectItem(j, "places");
        if (cJSON_IsNull(lv) || !lv) {
            got = 0;
        } else if (!cJSON_IsObject(lv) || !cJSON_IsArray(ps)) {
            snprintf(why, why_cap, "unreadable");
        } else {
            static kiosk_t k;   // the board's one reader: kept off the network task's stack
            memset(&k, 0, sizeof k);
            copy(k.level, sizeof k.level, cJSON_GetObjectItem(lv, "name"));
            copy(k.level_id, sizeof k.level_id, cJSON_GetObjectItem(lv, "id"));
            copy(k.ws, sizeof k.ws, cJSON_GetObjectItem(lv, "workspace_id"));
            k.more = cJSON_IsTrue(cJSON_GetObjectItem(j, "more")) || cJSON_GetArraySize(ps) > KIOSK_PLACES_MAX;
            bool whole = k.level_id[0] && k.ws[0];
            const cJSON *p;
            cJSON_ArrayForEach(p, ps) {
                if (k.n == KIOSK_PLACES_MAX) break;
                kiosk_place_t *x = &k.places[k.n];
                copy(x->name, sizeof x->name, cJSON_GetObjectItem(p, "name"));
                copy(x->kind, sizeof x->kind, cJSON_GetObjectItem(p, "kind"));
                copy(x->id, sizeof x->id, cJSON_GetObjectItem(p, "id"));
                // a booking the board cannot read is no free place: the whole answer is set aside
                if (!x->id[0] || !known_kind(x->kind)
                    || !range(cJSON_GetObjectItem(p, "now"), &x->taken, x->now_from, x->now_to)
                    || !range(cJSON_GetObjectItem(p, "next"), &x->has_next, x->next_from, x->next_to)) {
                    whole = false;
                    break;
                }
                k.n++;
            }
            if (whole) { *out = k; got = 1; }
            else snprintf(why, why_cap, "unreadable");
        }
    }
    cJSON_Delete(j);
    return got;
}

void kiosk_space_code(const kiosk_t *k, int i, char *out, int cap) {
    if (i < 0 || i >= k->n) { snprintf(out, cap, "%s", ""); return; }
    snprintf(out, cap, "deskilo://space?ws=%s&kind=%s&id=%s", k->ws, k->places[i].kind, k->places[i].id);
}
