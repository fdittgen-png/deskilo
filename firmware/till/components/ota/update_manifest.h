// SPDX-License-Identifier: AGPL-3.0-or-later
// #4460 (E09) -- an update's manifest: what a release says of its image, read and judged against this board before any
// byte of it is written. The manifest's own signature is checked first (update_controller, against the pinned keys);
// these are the rules on what it says. Wrong board, unknown key, expired policy, replay, downgrade, an incompatible
// journal or an image larger than the slot are refused here, before a boot slot is chosen. No ESP-IDF in here beyond
// cJSON: the host tests use it.
#pragma once
#include <stdbool.h>
#include <stdint.h>

#define UPDATE_KEYS_MAX 4

typedef struct {
    int ver[3];                // the image's version, major.minor.patch
    int min_ver[3];            // the lowest version the release policy lets a board run: never install below it
    char source_commit[41];    // the commit the image was built from (40 hex)
    char profile[32];          // the board profile it is built for (tools/till_flash.py's profiles)
    char chip[16];             // the chip target ("esp32", "esp32p4")
    int64_t image_size;        // the signed image's bytes
    char image_sha256[65];     // its SHA-256, lower-case hex
    char url[160];             // where it is downloaded, https only
    int protocol_min, protocol_max;   // the server protocol majors it speaks
    int journal_schema;        // the journal schema it writes
    int journal_read_min;      // the oldest journal schema it reads
    char key_id[24];           // the signing key's id
    int64_t policy_seq;        // the release policy's sequence: never lower than the one a board last took
    int64_t expires;           // the manifest's end, unix seconds
} update_manifest_t;

// The board as the manifest is judged against.
typedef struct {
    const char *profile;
    const char *chip;
    int ver[3];                // the running image's version
    int protocol;              // the server protocol major the board speaks
    int journal_schema;        // the schema of the records on this board
    int64_t slot_size;         // the inactive update slot's bytes
    int64_t last_policy_seq;   // the highest policy sequence the board took
    int64_t now;               // unix seconds from the verified clock (TLS needs it)
    const char *const *keys;   // the pinned signing key ids, NULL-ended
} update_board_t;

typedef enum {
    UM_OK,
    UM_UNREADABLE,     // a field missing or malformed
    UM_WRONG_PROFILE,
    UM_WRONG_CHIP,
    UM_UNKNOWN_KEY,
    UM_EXPIRED,
    UM_REPLAY,         // an older release policy than the board took
    UM_NOT_NEWER,      // the running version or older: rollback is the board's own, never offered
    UM_BELOW_MINIMUM,  // below the version the release policy permits
    UM_PROTOCOL,       // it does not speak the board's server protocol
    UM_JOURNAL,        // it cannot read the records on this board
    UM_TOO_LARGE,      // it does not fit the update slot
} um_verdict_t;

// Reads [json] into [out]; false (UM_UNREADABLE) for a missing or malformed field.
bool update_manifest_parse(const char *json, update_manifest_t *out);
// What this board makes of a readable manifest.
um_verdict_t update_manifest_check(const update_manifest_t *m, const update_board_t *b);
// Whether the image writes the records the running one reads: else activation waits until they are reconciled.
bool update_manifest_journal_same(const update_manifest_t *m, const update_board_t *b);
// The verdict as a trace word ("wrong_profile").
const char *um_reason(um_verdict_t v);
// "1.2.3" into [ver]; false for anything else.
bool update_version_parse(const char *s, int ver[3]);
// <0, 0, >0 as [a] is older, the same, newer than [b].
int update_version_cmp(const int a[3], const int b[3]);
