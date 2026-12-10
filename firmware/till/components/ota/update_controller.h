// SPDX-License-Identifier: AGPL-3.0-or-later
// #4460 (E09) -- where an update stands, and what may move it on. A release is offered, downloaded into the inactive slot
// and verified while the board sells; it is activated (the slot chosen, the board restarted) only when nothing of money
// or the drawer is in flight and the screen is idle. After the restart the new image must prove itself (boot_health.h)
// or the board goes back to the image it came from. No ESP-IDF in here: the host tests use it.
#pragma once
#include <stdbool.h>

typedef enum {
    UP_IDLE,             // no update
    UP_OFFERED,          // a manifest the board accepts (update_manifest.h)
    UP_DOWNLOADING,      // the image is being written to the inactive slot
    UP_VERIFIED,         // written whole, its hash and signature checked; the running slot is still the boot slot
    UP_READY_TO_REBOOT,  // the new slot is chosen: the board restarts into it
    UP_PENDING_HEALTH,   // running the new image, not yet accepted
    UP_ACCEPTED,         // the new image proved itself; rollback cancelled
    UP_ROLLED_BACK,      // the new image failed: the board runs the one it came from
    UP_FAILED,           // the download or its check failed; the boot slot never changed
} up_state_t;

typedef enum {
    UE_OFFER,            // an accepted manifest arrived
    UE_DOWNLOAD,         // start (or restart) writing the image
    UE_WRITTEN,          // written and verified
    UE_WRITE_FAILED,     // interrupted, short, wrong hash or signature
    UE_ACTIVATE,         // the board asks to restart into it (the guard decides)
    UE_REBOOTED,         // started on the new image
    UE_HEALTHY,          // boot_health accepted it
    UE_UNHEALTHY,        // boot_health refused it, or the board restarted before accepting it
    UE_DISMISS,          // a failed or finished update is put away
} up_event_t;

// What blocks a restart into a new image.
typedef struct {
    bool payment_in_flight;      // a payment sent and not answered
    bool intent_unresolved;      // a financial intent kept and not settled (pending.h)
    bool drawer_pulse_unacked;   // a drawer opened and not yet acknowledged
    bool ui_busy;                // a basket, a count or a screen the person is in
    bool journal_same;           // the new image writes the records the running one reads (update_manifest.h)
    bool reconciled;             // the records waiting for the server are all taken
} up_guard_t;

typedef enum { GUARD_OK, GUARD_PAYMENT, GUARD_INTENT, GUARD_DRAWER, GUARD_UI, GUARD_RECONCILE } up_block_t;

// Whether a restart into the new image may happen now; what holds it otherwise. Nothing is ever deleted to unblock it.
up_block_t update_activation_guard(const up_guard_t *g);
// The state after [e] in [s]; an event that does not apply leaves [s]. [g] is read on UE_ACTIVATE, [why] says what held it.
up_state_t update_next(up_state_t s, up_event_t e, const up_guard_t *g, up_block_t *why);
// Whether the boot slot may be changed in [s]: only once the image is written and verified.
bool update_may_select_slot(up_state_t s);
const char *update_state_name(up_state_t s);
