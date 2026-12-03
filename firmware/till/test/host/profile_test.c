// SPDX-License-Identifier: AGPL-3.0-or-later
// #4452 terminal_protocol_evolution and terminal_profile_switch as the board reads a catalogue's profile (main/profile.c):
//   cases     -- every case of the contract's protocol_cases.json (the file the app's Dart and the edge adapter read) is
//                accepted, or refused with its code, before anything is sold
//   implements -- the board implements exactly what the fixture says it does
//   profiles  -- every profile the adapter writes in profile_cases.json is spoken, its digest kept
//   switch    -- the same digest changes nothing; a new one is taken between customers and kept for the next during a sale
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "cJSON.h"
#include "profile.h"

static int failed, passed;
#define CHECK(cond, what) do { if (cond) passed++; else { failed++; printf("FAIL %s:%d %s\n", __FILE__, __LINE__, what); } } while (0)

static cJSON *load(const char *path) {
    FILE *f = fopen(path, "rb");
    if (!f) return NULL;
    static char text[131072];
    size_t n = fread(text, 1, sizeof text - 1, f);
    fclose(f);
    text[n] = 0;
    return cJSON_Parse(text);
}

static void cases(const char *dir) {
    char path[512];
    snprintf(path, sizeof path, "%s/protocol_cases.json", dir);
    cJSON *doc = load(path);
    CHECK(doc != NULL, "protocol_cases.json is readable");
    if (!doc) return;
    const cJSON *c;
    int n = 0;
    cJSON_ArrayForEach(c, cJSON_GetObjectItem(doc, "cases")) {
        const char *name = cJSON_GetObjectItem(c, "name")->valuestring, *want = cJSON_GetObjectItem(c, "expect")->valuestring;
        profile_t p;
        bool spoken = profile_read(cJSON_GetObjectItem(c, "document"), &p);
        char got[64];
        snprintf(got, sizeof got, spoken ? "accept" : "unsupported:%s", p.refusal);
        if (strcmp(got, want)) printf("  %s: %s, the contract says %s\n", name, got, want);
        CHECK(!strcmp(got, want), name);
        n++;
    }
    CHECK(n > 0, "the fixture names cases");
    int m;
    const char *const *mine = profile_implemented(&m);
    const cJSON *imp = cJSON_GetObjectItem(doc, "implements"), *i;
    int k = 0;
    cJSON_ArrayForEach(i, imp) {
        CHECK(k < m && !strcmp(i->valuestring, mine[k]), "the board implements what the fixture says, in its order");
        k++;
    }
    CHECK(k == m, "and nothing more");
    cJSON_Delete(doc);
}

static void profiles(const char *dir) {
    char path[512];
    snprintf(path, sizeof path, "%s/profile_cases.json", dir);
    cJSON *doc = load(path);
    CHECK(doc != NULL, "profile_cases.json is readable");
    if (!doc) return;
    const cJSON *c;
    cJSON_ArrayForEach(c, cJSON_GetObjectItem(doc, "cases")) {
        const cJSON *prof = cJSON_GetObjectItem(c, "profile"), *d = cJSON_GetObjectItem(prof, "digest");
        profile_t p;
        CHECK(profile_read(prof, &p), cJSON_GetObjectItem(c, "name")->valuestring);
        CHECK(!strcmp(p.digest, cJSON_IsString(d) ? d->valuestring : ""), "its digest kept, or none");
    }
    cJSON_Delete(doc);
}

static void absent_and_switch(void) {
    profile_t p;
    CHECK(profile_read(NULL, &p) && !p.digest[0], "an adapter that sends no profile: spoken, no digest");
    const char *a = "aa", *b = "bb";
    CHECK(profile_step(a, a, true) == PROFILE_SAME && profile_step(a, a, false) == PROFILE_SAME, "the same digest: nothing changes");
    CHECK(profile_step(a, b, true) == PROFILE_APPLY, "a new one between customers: taken now");
    CHECK(profile_step(a, b, false) == PROFILE_STAGE, "a new one during a sale: kept for the next customer");
    CHECK(profile_step("", "", false) == PROFILE_STAGE, "no digest is never the same: kept for the next customer");
    CHECK(profile_step("", "", true) == PROFILE_APPLY, "and taken between customers");
}

int main(int argc, char **argv) {
    const char *dir = argc > 1 ? argv[1] : "contracts/embedded_till/v1/fixtures";
    cases(dir);
    profiles(dir);
    absent_and_switch();
    printf("profile: %d passed, %d failed\n", passed, failed);
    return failed ? 1 : 0;
}
