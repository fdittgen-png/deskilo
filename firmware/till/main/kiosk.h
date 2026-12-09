// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4761 -- a kiosk: the wall screen of one level. What the board keeps of the server's answer (kiosk.read): the level,
// and its places each Free or Taken with the booking's local times and the next one today; never who booked. Pure: the
// network task reads the answer, the screen draws it, and the host tests read both rules.
#pragma once

#include <stdbool.h>

#if defined(__has_include)
#if __has_include("sdkconfig.h")
#include "sdkconfig.h"
#endif
#endif

// The places a board keeps: the 10.1 in CrowPanel shows the server's whole page (60), a small board the first eight.
#ifndef KIOSK_PLACES_MAX
#if defined(CONFIG_DESKILO_BOARD_CROWPANEL_P4) && CONFIG_DESKILO_BOARD_CROWPANEL_P4
#define KIOSK_PLACES_MAX 60
#else
#define KIOSK_PLACES_MAX 8
#endif
#endif

typedef struct {
    char name[32];
    char kind[8];     // "office", "desk" or "seat": the space code's kind
    char id[40];
    bool taken;
    char now_from[6], now_to[6];
    bool has_next;
    char next_from[6], next_to[6];
} kiosk_place_t;

typedef struct {
    char level[48];
    char level_id[40];
    char ws[40];
    int n;
    bool more;   // the level has places the board does not show
    kiosk_place_t places[KIOSK_PLACES_MAX];
} kiosk_t;

// Reads an answer of kiosk.read into [out]: 1 with the level, 0 when the owner chose none (or it was removed), -1 with
// the reason in [why] ("unreadable" for an answer the board cannot read whole: a place whose state it cannot read is
// never shown Free).
int kiosk_parse(const char *json, kiosk_t *out, char *why, int why_cap);

// The space code of place [i], as its printed label carries it: the person's app opens the place from it.
void kiosk_space_code(const kiosk_t *k, int i, char *out, int cap);
