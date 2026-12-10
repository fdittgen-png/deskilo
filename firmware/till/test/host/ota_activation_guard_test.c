// SPDX-License-Identifier: AGPL-3.0-or-later
// #4460 ota_activation_guard_test (components/ota/update_controller.c): an update downloads while the board sells and
// restarts into the new image only when nothing of money or the drawer is in flight and the screen is idle; an image that
// writes another journal waits until the records are reconciled; a failed download never changes the boot slot.
// Run: ./run.sh (exit 0 = all passed).
#include <stdio.h>
#include "update_controller.h"

static int failed, passed;
#define CHECK(cond, what) do { if (cond) passed++; else { failed++; printf("FAIL %s:%d %s\n", __FILE__, __LINE__, what); } } while (0)

static const up_guard_t idle = {.journal_same = true};

static up_state_t verified(void) {
    up_state_t s = UP_IDLE;
    s = update_next(s, UE_OFFER, NULL, NULL);
    s = update_next(s, UE_DOWNLOAD, NULL, NULL);
    return update_next(s, UE_WRITTEN, NULL, NULL);
}

static void held(up_guard_t g, up_block_t expect, const char *what) {
    up_block_t why;
    up_state_t s = update_next(verified(), UE_ACTIVATE, &g, &why);
    CHECK(s == UP_VERIFIED && why == expect, what);
}

static void blocked(void) {
    held((up_guard_t){.payment_in_flight = true, .journal_same = true}, GUARD_PAYMENT, "a payment in flight holds the restart");
    held((up_guard_t){.intent_unresolved = true, .journal_same = true}, GUARD_INTENT, "an unsettled payment kept holds it");
    held((up_guard_t){.drawer_pulse_unacked = true, .journal_same = true}, GUARD_DRAWER, "a drawer not acknowledged holds it");
    held((up_guard_t){.ui_busy = true, .journal_same = true}, GUARD_UI, "a basket or a count on the screen holds it");
    held((up_guard_t){.journal_same = false}, GUARD_RECONCILE, "another journal waits for the records to be reconciled");
}

static void allowed(void) {
    up_block_t why;
    CHECK(update_next(verified(), UE_ACTIVATE, &idle, &why) == UP_READY_TO_REBOOT && why == GUARD_OK, "an idle board restarts into it");
    up_guard_t queued = {.journal_same = false, .reconciled = true};
    CHECK(update_next(verified(), UE_ACTIVATE, &queued, &why) == UP_READY_TO_REBOOT, "another journal, once reconciled");
    CHECK(update_next(verified(), UE_ACTIVATE, NULL, &why) == UP_VERIFIED, "with no guard read, nothing restarts");
}

static void slot(void) {
    up_state_t s = update_next(UP_IDLE, UE_OFFER, NULL, NULL);
    CHECK(s == UP_OFFERED && !update_may_select_slot(s), "an offer chooses no slot");
    s = update_next(s, UE_DOWNLOAD, NULL, NULL);
    CHECK(s == UP_DOWNLOADING && !update_may_select_slot(s), "nor does a download under way");
    s = update_next(s, UE_WRITE_FAILED, NULL, NULL);
    CHECK(s == UP_FAILED && !update_may_select_slot(s), "an interrupted or wrong image fails, the boot slot unchanged");
    CHECK(update_next(s, UE_ACTIVATE, &idle, NULL) == UP_FAILED, "and a failed image is never activated");
    s = update_next(s, UE_OFFER, NULL, NULL);
    CHECK(s == UP_OFFERED, "the release is offered again");
    s = update_next(update_next(s, UE_DOWNLOAD, NULL, NULL), UE_DOWNLOAD, NULL, NULL);
    CHECK(s == UP_DOWNLOADING, "and the download starts over");
    CHECK(update_may_select_slot(update_next(s, UE_WRITTEN, NULL, NULL)), "only a written, verified image may be selected");
}

static void skipped(void) {
    CHECK(update_next(UP_IDLE, UE_WRITTEN, NULL, NULL) == UP_IDLE, "a write without a download changes nothing");
    CHECK(update_next(UP_OFFERED, UE_ACTIVATE, &idle, NULL) == UP_OFFERED, "an offer is never activated before it is written");
    CHECK(update_next(UP_DOWNLOADING, UE_OFFER, NULL, NULL) == UP_DOWNLOADING, "a second offer does not cut a download");
    CHECK(update_next(UP_PENDING_HEALTH, UE_OFFER, NULL, NULL) == UP_PENDING_HEALTH, "nor one being proven");
}

int main(void) {
    blocked();
    allowed();
    slot();
    skipped();
    printf("ota_activation_guard: %d passed, %d failed\n", passed, failed);
    return failed ? 1 : 0;
}
