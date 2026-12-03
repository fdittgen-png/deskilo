// SPDX-License-Identifier: AGPL-3.0-or-later
// #4455 -- when the board tells the server the payment it keeps and has not settled (or that it keeps none): at start and
// whenever the kept payment changes, one try now and then until the server took it. A payment of another business is not
// this binding's to report. No ESP-IDF in here: the host tests use it.
#pragma once
#include <stdbool.h>

// Idle ticks between two tries the server did not take.
#define PENDING_REPORT_EVERY 30

typedef struct {
    bool due;   // the server has yet to hear what the board keeps
    int wait;   // idle ticks before the next try
} pending_report_t;

// A board that just started: the server has yet to hear what it keeps.
void pending_report_start(pending_report_t *r);
// The kept payment changed (saved, settled or dropped): tell the server at the next tick.
void pending_report_changed(pending_report_t *r);
// One idle tick: whether to try now. A true asks the caller to load the kept payment and call pending_report_done.
bool pending_report_tick(pending_report_t *r);
// What came of the try: [foreign] a payment of another business (nothing sent, nothing due), else whether the server
// [taken] the report.
void pending_report_done(pending_report_t *r, bool foreign, bool taken);
