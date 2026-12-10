// SPDX-License-Identifier: AGPL-3.0-or-later
// #4466 -- what the app hands a board that is not set up, over the secured local link (Wi-Fi provisioning, Security 2):
// the installation (its server and publishable key), the owner's one-time connection code and the screen's language. The
// Wi-Fi itself comes through the provisioning protocol's own endpoint. Everything here is checked before it is kept: a
// server that is not the board's server rule, a key with other characters, a code that is not a connection code, or a
// language the board does not speak is refused and nothing is kept. Never a password or a token. cJSON only: the host tests
// use it.
#pragma once
#include <stdbool.h>
#include <stddef.h>

#include "enroll.h"

// The provisioning endpoint the app writes this to (beside "prov-config", "prov-session" and "proto-ver")
#define PROV_SETUP_ENDPOINT "deskilo-setup"

typedef struct {
    char url[96];                       // cfg_t.url
    char anon[200];                     // cfg_t.anon
    char code[ENROLL_CODE_LEN + 1];     // the connection code, as the server reads it (enroll.h)
    char lang[6];                       // en, de, fr, es or it; "" keeps the board's
} prov_setup_t;

typedef enum { PS_OK, PS_UNREADABLE, PS_URL, PS_KEY, PS_CODE, PS_LANG } ps_verdict_t;

// Reads the app's JSON ({"url":..,"anon":..,"code":..,"lang":..}) of [len] bytes into [out].
ps_verdict_t prov_setup_parse(const char *json, size_t len, prov_setup_t *out);
// The verdict as a trace word ("code").
const char *ps_reason(ps_verdict_t v);
