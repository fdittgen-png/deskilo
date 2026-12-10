// SPDX-License-Identifier: AGPL-3.0-or-later
#include "prov_setup.h"

#include <stdio.h>
#include <string.h>

#include "cJSON.h"
#include "server_url.h"

static const char *text(const cJSON *o, const char *name) {
    const cJSON *v = cJSON_GetObjectItemCaseSensitive(o, name);
    return cJSON_IsString(v) ? v->valuestring : NULL;
}

static bool key_ok(const char *k) {
    size_t n = strlen(k);
    if (n < 20 || n >= sizeof ((prov_setup_t *)0)->anon) return false;
    for (const char *c = k; *c; c++)
        if (!((*c >= 'a' && *c <= 'z') || (*c >= 'A' && *c <= 'Z') || (*c >= '0' && *c <= '9') || *c == '_' || *c == '-' ||
              *c == '.'))
            return false;
    return true;
}

static bool lang_ok(const char *l) {
    static const char *const codes[] = {"en", "de", "fr", "es", "it"};
    for (unsigned i = 0; i < sizeof codes / sizeof *codes; i++)
        if (!strcmp(l, codes[i])) return true;
    return false;
}

ps_verdict_t prov_setup_parse(const char *json, size_t len, prov_setup_t *out) {
    memset(out, 0, sizeof *out);
    cJSON *o = json ? cJSON_ParseWithLength(json, len) : NULL;
    if (!cJSON_IsObject(o)) { cJSON_Delete(o); return PS_UNREADABLE; }
    const char *url = text(o, "url"), *anon = text(o, "anon"), *code = text(o, "code"), *lang = text(o, "lang");
    ps_verdict_t v = PS_OK;
    if (!url || strlen(url) >= sizeof out->url || !server_url_ok(url, sizeof out->url)) v = PS_URL;
    else if (!anon || !key_ok(anon)) v = PS_KEY;
    else if (!code || !enroll_code_normal(code, out->code)) v = PS_CODE;
    else if (lang && !lang_ok(lang)) v = PS_LANG;
    if (v == PS_OK) {
        snprintf(out->url, sizeof out->url, "%s", url);
        snprintf(out->anon, sizeof out->anon, "%s", anon);
        if (lang) snprintf(out->lang, sizeof out->lang, "%s", lang);
    } else memset(out, 0, sizeof *out);
    cJSON_Delete(o);
    return v;
}

const char *ps_reason(ps_verdict_t v) {
    switch (v) {
        case PS_OK: return "ok";
        case PS_UNREADABLE: return "unreadable";
        case PS_URL: return "url";
        case PS_KEY: return "key";
        case PS_CODE: return "code";
        case PS_LANG: return "lang";
    }
    return "unknown";
}
