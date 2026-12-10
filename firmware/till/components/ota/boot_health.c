// SPDX-License-Identifier: AGPL-3.0-or-later
#include "boot_health.h"

health_verdict_t boot_health(const boot_health_t *h) {
    if (!h->records_readable || !h->display_up || !h->input_running) return HEALTH_ROLLBACK;
    if (h->server_answered) return HEALTH_ACCEPT;
    return h->attempts >= BOOT_HEALTH_ATTEMPTS ? HEALTH_ROLLBACK : HEALTH_WAIT;
}
