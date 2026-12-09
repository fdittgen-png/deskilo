// SPDX-License-Identifier: AGPL-3.0-or-later
#include "update_manifest.h"
#include <stdio.h>
#include <string.h>
#include "cJSON.h"

bool update_version_parse(const char *s, int ver[3]) {
    if (!s) return false;
    int n = 0;
    if (sscanf(s, "%d.%d.%d%n", &ver[0], &ver[1], &ver[2], &n) != 3 || s[n] != 0) return false;
    for (int i = 0; i < 3; i++) if (ver[i] < 0 || ver[i] > 9999) return false;
    return true;
}

int update_version_cmp(const int a[3], const int b[3]) {
    for (int i = 0; i < 3; i++) if (a[i] != b[i]) return a[i] < b[i] ? -1 : 1;
    return 0;
}

static bool hex_of_len(const char *s, size_t n) {
    if (!s || strlen(s) != n) return false;
    for (size_t i = 0; i < n; i++) if (!((s[i] >= '0' && s[i] <= '9') || (s[i] >= 'a' && s[i] <= 'f'))) return false;
    return true;
}

static bool str(const cJSON *j, const char *key, char *out, size_t cap) {
    const cJSON *v = cJSON_GetObjectItemCaseSensitive(j, key);
    if (!cJSON_IsString(v) || !v->valuestring[0] || strlen(v->valuestring) >= cap) return false;
    snprintf(out, cap, "%s", v->valuestring);
    return true;
}

static bool num(const cJSON *j, const char *key, int64_t lo, int64_t hi, int64_t *out) {
    const cJSON *v = cJSON_GetObjectItemCaseSensitive(j, key);
    if (!cJSON_IsNumber(v)) return false;
    double d = v->valuedouble;
    // the range first (a NaN, an infinity or 1e400 fails it), so the cast below is always defined
    if (!(d >= (double)lo && d <= (double)hi)) return false;
    if (d != (double)(int64_t)d) return false;
    *out = (int64_t)d;
    return true;
}

bool update_manifest_parse(const char *json, update_manifest_t *out) {
    memset(out, 0, sizeof *out);
    cJSON *j = cJSON_Parse(json);
    if (!cJSON_IsObject(j)) { cJSON_Delete(j); return false; }
    char version[16], min_version[16];
    int64_t size, pmin, pmax, js, jr, seq, exp;
    bool ok = str(j, "version", version, sizeof version) && update_version_parse(version, out->ver) &&
              str(j, "min_version", min_version, sizeof min_version) && update_version_parse(min_version, out->min_ver) &&
              str(j, "source_commit", out->source_commit, sizeof out->source_commit) && hex_of_len(out->source_commit, 40) &&
              str(j, "profile", out->profile, sizeof out->profile) &&
              str(j, "chip", out->chip, sizeof out->chip) &&
              num(j, "image_size", 1, INT32_MAX, &size) &&
              str(j, "image_sha256", out->image_sha256, sizeof out->image_sha256) && hex_of_len(out->image_sha256, 64) &&
              str(j, "url", out->url, sizeof out->url) && !strncmp(out->url, "https://", 8) && !strpbrk(out->url, " \"\\@") &&
              num(j, "protocol_min", 1, 999, &pmin) && num(j, "protocol_max", pmin, 999, &pmax) &&
              num(j, "journal_schema", 0, 9999, &js) && num(j, "journal_read_min", 0, js, &jr) &&
              str(j, "key_id", out->key_id, sizeof out->key_id) &&
              num(j, "policy_seq", 0, INT64_C(1) << 52, &seq) &&
              num(j, "expires", 1, INT64_C(1) << 40, &exp);
    cJSON_Delete(j);
    if (!ok) { memset(out, 0, sizeof *out); return false; }
    out->image_size = size;
    out->protocol_min = (int)pmin;
    out->protocol_max = (int)pmax;
    out->journal_schema = (int)js;
    out->journal_read_min = (int)jr;
    out->policy_seq = seq;
    out->expires = exp;
    return true;
}

um_verdict_t update_manifest_check(const update_manifest_t *m, const update_board_t *b) {
    if (strcmp(m->profile, b->profile)) return UM_WRONG_PROFILE;
    if (strcmp(m->chip, b->chip)) return UM_WRONG_CHIP;
    bool known = false;
    for (const char *const *k = b->keys; k && *k && !known; k++) known = !strcmp(*k, m->key_id);
    if (!known) return UM_UNKNOWN_KEY;
    if (m->expires <= b->now) return UM_EXPIRED;
    if (m->policy_seq < b->last_policy_seq) return UM_REPLAY;
    if (update_version_cmp(m->ver, b->ver) <= 0) return UM_NOT_NEWER;
    if (update_version_cmp(m->ver, m->min_ver) < 0) return UM_BELOW_MINIMUM;
    if (b->protocol < m->protocol_min || b->protocol > m->protocol_max) return UM_PROTOCOL;
    if (b->journal_schema < m->journal_read_min || b->journal_schema > m->journal_schema) return UM_JOURNAL;
    if (m->image_size > b->slot_size) return UM_TOO_LARGE;
    return UM_OK;
}

bool update_manifest_journal_same(const update_manifest_t *m, const update_board_t *b) {
    return m->journal_schema == b->journal_schema;
}

const char *um_reason(um_verdict_t v) {
    static const char *const words[] = {"ok", "unreadable", "wrong_profile", "wrong_chip", "unknown_key", "expired",
                                        "replay", "not_newer", "below_minimum", "protocol", "journal", "too_large"};
    return (unsigned)v < sizeof words / sizeof *words ? words[v] : "unknown";
}
