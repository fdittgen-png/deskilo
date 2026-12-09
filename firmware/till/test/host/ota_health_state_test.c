// SPDX-License-Identifier: AGPL-3.0-or-later
// #4460 ota_health_state_test (components/ota/boot_health.c, update_controller.c): a new image that starts, reads its
// records and reaches the server within the bounded attempts is accepted; one that fails a check of its own, or never
// reaches the server, goes back to the image it came from; a restart before acceptance is a rollback too.
// Run: ./run.sh (exit 0 = all passed).
#include <stdio.h>
#include "boot_health.h"
#include "update_controller.h"

static int failed, passed;
#define CHECK(cond, what) do { if (cond) passed++; else { failed++; printf("FAIL %s:%d %s\n", __FILE__, __LINE__, what); } } while (0)

static const boot_health_t up = {.records_readable = true, .display_up = true, .input_running = true};

static void verdicts(void) {
    boot_health_t h = up;
    CHECK(boot_health(&h) == HEALTH_WAIT, "started, the server not yet asked: wait");
    h.server_answered = true;
    h.attempts = 1;
    CHECK(boot_health(&h) == HEALTH_ACCEPT, "the server answered: accepted");
    h = up;
    h.records_readable = false;
    h.server_answered = true;
    CHECK(boot_health(&h) == HEALTH_ROLLBACK, "records it cannot read: back at once, whatever the server says");
    h = up;
    h.display_up = false;
    CHECK(boot_health(&h) == HEALTH_ROLLBACK, "a screen that did not start");
    h = up;
    h.input_running = false;
    CHECK(boot_health(&h) == HEALTH_ROLLBACK, "an input task that does not answer");
    h = up;
    h.attempts = BOOT_HEALTH_ATTEMPTS - 1;
    CHECK(boot_health(&h) == HEALTH_WAIT, "no answer yet within the attempts: wait");
    h.attempts = BOOT_HEALTH_ATTEMPTS;
    CHECK(boot_health(&h) == HEALTH_ROLLBACK, "no answer after them: back, never an endless wait or restart loop");
}

static void states(void) {
    up_state_t s = UP_READY_TO_REBOOT;
    s = update_next(s, UE_REBOOTED, NULL, NULL);
    CHECK(s == UP_PENDING_HEALTH, "restarted into it: being proven");
    CHECK(update_next(s, UE_HEALTHY, NULL, NULL) == UP_ACCEPTED, "proven: accepted");
    CHECK(update_next(s, UE_UNHEALTHY, NULL, NULL) == UP_ROLLED_BACK, "refused: rolled back");
    CHECK(update_next(UP_READY_TO_REBOOT, UE_UNHEALTHY, NULL, NULL) == UP_ROLLED_BACK, "a restart before it was proven: rolled back");
    CHECK(update_next(UP_ACCEPTED, UE_UNHEALTHY, NULL, NULL) == UP_ACCEPTED, "an accepted image is not rolled back later");
    CHECK(update_next(UP_ROLLED_BACK, UE_DISMISS, NULL, NULL) == UP_IDLE, "a rollback is put away, the old image running");
    CHECK(update_next(UP_ROLLED_BACK, UE_OFFER, NULL, NULL) == UP_OFFERED, "and a later release may be offered");
}

int main(void) {
    verdicts();
    states();
    printf("ota_health_state: %d passed, %d failed\n", passed, failed);
    return failed ? 1 : 0;
}
