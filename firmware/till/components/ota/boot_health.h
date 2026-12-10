// SPDX-License-Identifier: AGPL-3.0-or-later
// #4460 (E09) -- whether a new image proved itself after the restart into it. Its own checks (the records readable, the
// board and screen up, the input task running) must pass at once; the server must answer a read-only, authenticated call
// within BOOT_HEALTH_ATTEMPTS tries. Nothing is paid, no drawer opens and no record changes while it is judged. Only an
// accepted image cancels the rollback; a refused one goes back to the image the board came from, and a board without a
// network is not restarted again and again: the attempts are bounded. No ESP-IDF in here: the host tests use it.
#pragma once
#include <stdbool.h>

#define BOOT_HEALTH_ATTEMPTS 6

typedef struct {
    bool records_readable;   // the settings, the payment kept and the journal open
    bool display_up;         // the board and its screen started
    bool input_running;      // the touch or key task answers
    bool server_answered;    // the read-only authenticated call answered (any refusal of the till is still an answer)
    int attempts;            // the server calls tried so far
} boot_health_t;

typedef enum { HEALTH_WAIT, HEALTH_ACCEPT, HEALTH_ROLLBACK } health_verdict_t;

health_verdict_t boot_health(const boot_health_t *h);
