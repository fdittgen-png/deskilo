// SPDX-License-Identifier: AGPL-3.0-or-later
#include "update_controller.h"
#include <stddef.h>

up_block_t update_activation_guard(const up_guard_t *g) {
    if (g->payment_in_flight) return GUARD_PAYMENT;
    if (g->intent_unresolved) return GUARD_INTENT;
    if (g->drawer_pulse_unacked) return GUARD_DRAWER;
    if (g->ui_busy) return GUARD_UI;
    if (!g->journal_same && !g->reconciled) return GUARD_RECONCILE;
    return GUARD_OK;
}

up_state_t update_next(up_state_t s, up_event_t e, const up_guard_t *g, up_block_t *why) {
    if (why) *why = GUARD_OK;
    switch (e) {
    case UE_OFFER: return s == UP_IDLE || s == UP_FAILED || s == UP_ROLLED_BACK || s == UP_ACCEPTED ? UP_OFFERED : s;
    case UE_DOWNLOAD: return s == UP_OFFERED || s == UP_DOWNLOADING ? UP_DOWNLOADING : s;
    case UE_WRITTEN: return s == UP_DOWNLOADING ? UP_VERIFIED : s;
    case UE_WRITE_FAILED: return s == UP_DOWNLOADING ? UP_FAILED : s;
    case UE_ACTIVATE: {
        if (s != UP_VERIFIED) return s;
        up_block_t b = g ? update_activation_guard(g) : GUARD_UI;
        if (why) *why = b;
        return b == GUARD_OK ? UP_READY_TO_REBOOT : s;
    }
    case UE_REBOOTED: return s == UP_READY_TO_REBOOT ? UP_PENDING_HEALTH : s;
    case UE_HEALTHY: return s == UP_PENDING_HEALTH ? UP_ACCEPTED : s;
    case UE_UNHEALTHY: return s == UP_PENDING_HEALTH || s == UP_READY_TO_REBOOT ? UP_ROLLED_BACK : s;
    case UE_DISMISS: return s == UP_FAILED || s == UP_ROLLED_BACK || s == UP_ACCEPTED ? UP_IDLE : s;
    }
    return s;
}

bool update_may_select_slot(up_state_t s) { return s == UP_VERIFIED || s == UP_READY_TO_REBOOT; }

const char *update_state_name(up_state_t s) {
    static const char *const names[] = {"idle", "offered", "downloading", "verified", "ready_to_reboot", "pending_health",
                                        "accepted", "rolled_back", "failed"};
    return (unsigned)s < sizeof names / sizeof *names ? names[s] : "unknown";
}
