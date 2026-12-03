// SPDX-License-Identifier: AGPL-3.0-or-later
// #4455 -- when the board tells the server the payment it keeps: at start, after a change, again now and then until taken,
// never for a payment of another business; and what it says of a code refused while it keeps one.
#include <stdio.h>
#include "enroll.h"
#include "pending_report.h"

static int failed;
#define CHECK(cond, what) do { if (!(cond)) { printf("FAIL: %s\n", what); failed++; } } while (0)

// Idle ticks until the reporter asks to try, at most [limit]; -1 when it never does.
static int ticks_to_try(pending_report_t *r, int limit) {
    for (int i = 0; i < limit; i++)
        if (pending_report_tick(r)) return i;
    return -1;
}

int main(void) {
    pending_report_t r;
    pending_report_start(&r);
    CHECK(ticks_to_try(&r, 1) == 0, "a board that just started tells the server at once");
    pending_report_done(&r, false, true);
    CHECK(ticks_to_try(&r, 1000) == -1, "taken: nothing more is sent");

    pending_report_changed(&r);
    CHECK(ticks_to_try(&r, 1) == 0, "a saved, settled or dropped payment is told at the next tick");
    pending_report_done(&r, false, false);
    CHECK(ticks_to_try(&r, PENDING_REPORT_EVERY + 1) == PENDING_REPORT_EVERY, "not taken: tried again after the pause, not before");
    pending_report_done(&r, false, false);
    pending_report_changed(&r);
    CHECK(ticks_to_try(&r, PENDING_REPORT_EVERY + 1) == PENDING_REPORT_EVERY, "a change while the server does not answer keeps the pause");
    pending_report_done(&r, false, true);
    CHECK(ticks_to_try(&r, 1000) == -1, "taken after a pause: done");

    pending_report_changed(&r);
    CHECK(ticks_to_try(&r, 1) == 0, "a payment kept again is told");
    pending_report_done(&r, true, false);
    CHECK(ticks_to_try(&r, 1000) == -1, "a payment of another business is never sent, nor tried again");

    CHECK(claim_refusal_of("pending_payment") == CLAIM_PENDING_PAYMENT, "a code refused while the board keeps a payment says so");
    CHECK(claim_refusal_of("code_expired") == CLAIM_REFUSED, "another refusal names its reason");
    CHECK(claim_refusal_of("") == CLAIM_REFUSED && claim_refusal_of(NULL) == CLAIM_REFUSED, "and no reason too");

    if (failed) { printf("pending_report_test: %d failed\n", failed); return 1; }
    printf("pending_report_test: all passed\n");
    return 0;
}
