// SPDX-License-Identifier: AGPL-3.0-or-later
// #4452 -- the profile a catalogue answer carries (contracts/embedded_till/v1, docs/design/embedded-till-contract.md): the
// protocol it is written in, the capabilities it requires and the digest of its items and layout. The board sells only a
// profile it speaks, and takes a new one only between customers. No ESP-IDF in here: the host tests use it.
#pragma once
#include <stdbool.h>

struct cJSON;

#define PROFILE_DIGEST 65    // 64 hex characters and the end
#define PROFILE_CODE 32

typedef struct {
    char digest[PROFILE_DIGEST];   // empty: none given (an adapter before #4452, or content the canonical form cannot carry)
    char refusal[PROFILE_CODE];    // why the board does not speak it: protocol_missing, protocol_major, capabilities_missing,
                                   // capability_unknown, capability_not_implemented
} profile_t;

// The capabilities this board implements, by their contract names; n_out gets their number.
const char *const *profile_implemented(int *n_out);

// Reads [profile] (the catalogue's `profile`, may be NULL) into [out]. True when the board speaks it; an absent profile
// is spoken (the adapter before #4452 sends none). False with out->refusal set otherwise.
bool profile_read(const struct cJSON *profile, profile_t *out);

typedef enum {
    PROFILE_SAME,    // the digest the board holds: nothing changes
    PROFILE_APPLY,   // the board is between customers: take it now
    PROFILE_STAGE,   // a sale is on: keep it for the next customer
} profile_step_t;

// What to do with a catalogue read of digest [read] while the board holds [held]; [idle] when no sale is on (an empty
// basket and no payment in flight). An empty digest is never the same as another.
profile_step_t profile_step(const char *held, const char *read, bool idle);
