// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4761 -- the kiosk's answer as the board reads it: the level and its places, Free or Taken with their times; an
// answer it cannot read whole shows nothing (never Free); a level not chosen; the server's reason; the places past what
// the board keeps; the space code of a place.
#include <stdio.h>
#include <string.h>

#include "kiosk.h"

static int failed;
#define CHECK(c) do { if (!(c)) { printf("FAIL %s:%d %s\n", __FILE__, __LINE__, #c); failed++; } } while (0)

static const char *LEVEL =
    "{\"ok\":true,\"more\":false,"
    "\"level\":{\"id\":\"l1\",\"name\":\"Ground\",\"workspace_id\":\"w1\"},"
    "\"places\":["
    "{\"kind\":\"office\",\"id\":\"o1\",\"name\":\"Meeting room\",\"now\":null,\"next\":{\"from\":\"14:00\",\"to\":\"15:00\"}},"
    "{\"kind\":\"seat\",\"id\":\"s1\",\"name\":\"Window seat\",\"now\":{\"from\":\"09:00\",\"to\":\"12:30\"},\"next\":null}]}";

int main(void) {
    static kiosk_t k;
    char why[32];

    CHECK(kiosk_parse(LEVEL, &k, why, sizeof why) == 1);
    CHECK(!strcmp(k.level, "Ground") && !strcmp(k.ws, "w1") && k.n == 2 && !k.more);
    CHECK(!k.places[0].taken && k.places[0].has_next && !strcmp(k.places[0].next_from, "14:00"));
    CHECK(k.places[1].taken && !strcmp(k.places[1].now_to, "12:30") && !k.places[1].has_next);

    char code[128];
    kiosk_space_code(&k, 1, code, sizeof code);
    CHECK(!strcmp(code, "deskilo://space?ws=w1&kind=seat&id=s1"));
    kiosk_space_code(&k, 5, code, sizeof code);
    CHECK(code[0] == 0);

    // a level not chosen, or removed: no places, no state
    CHECK(kiosk_parse("{\"ok\":true,\"level\":null}", &k, why, sizeof why) == 0);

    // the server's refusal is the reason; garbage is unreadable
    CHECK(kiosk_parse("{\"ok\":false,\"reason\":\"purpose_other\"}", &k, why, sizeof why) == -1 && !strcmp(why, "purpose_other"));
    CHECK(kiosk_parse("not json", &k, why, sizeof why) == -1 && !strcmp(why, "unreadable"));

    // a booking the board cannot read: nothing is shown, never Free
    k.n = 7;
    CHECK(kiosk_parse("{\"ok\":true,\"level\":{\"id\":\"l1\",\"name\":\"G\",\"workspace_id\":\"w1\"},"
                      "\"places\":[{\"kind\":\"seat\",\"id\":\"s1\",\"name\":\"A\",\"now\":{\"from\":\"9\"},\"next\":null}]}",
                      &k, why, sizeof why) == -1 && !strcmp(why, "unreadable"));
    CHECK(k.n == 7);   // what the screen had is kept
    CHECK(kiosk_parse("{\"ok\":true,\"level\":{\"id\":\"l1\",\"name\":\"G\",\"workspace_id\":\"w1\"},"
                      "\"places\":[{\"kind\":\"level\",\"id\":\"x\",\"name\":\"A\",\"now\":null,\"next\":null}]}",
                      &k, why, sizeof why) == -1);

    // more places than the board keeps: the first ones, and it says there are more
    char big[8192];
    int n = snprintf(big, sizeof big, "{\"ok\":true,\"more\":false,\"level\":{\"id\":\"l1\",\"name\":\"G\",\"workspace_id\":\"w1\"},\"places\":[");
    for (int i = 0; i < KIOSK_PLACES_MAX + 3; i++)
        n += snprintf(big + n, sizeof big - n, "%s{\"kind\":\"seat\",\"id\":\"s%d\",\"name\":\"S%d\",\"now\":null,\"next\":null}", i ? "," : "", i, i);
    snprintf(big + n, sizeof big - n, "]}");
    CHECK(kiosk_parse(big, &k, why, sizeof why) == 1);
    CHECK(k.n == KIOSK_PLACES_MAX && k.more);

    if (failed) { printf("kiosk: %d failed\n", failed); return 1; }
    printf("kiosk: all passed\n");
    return 0;
}
