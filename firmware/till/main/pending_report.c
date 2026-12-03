// SPDX-License-Identifier: AGPL-3.0-or-later
// #4455 -- when the board reports the payment it keeps; see pending_report.h.
#include "pending_report.h"

void pending_report_start(pending_report_t *r) {
    r->due = true;
    r->wait = 0;
}

void pending_report_changed(pending_report_t *r) {
    r->due = true;
}

bool pending_report_tick(pending_report_t *r) {
    if (!r->due) return false;
    if (r->wait > 0) { r->wait--; return false; }
    return true;
}

void pending_report_done(pending_report_t *r, bool foreign, bool taken) {
    if (foreign || taken) {
        r->due = false;
        r->wait = 0;
    } else r->wait = PENDING_REPORT_EVERY;
}
