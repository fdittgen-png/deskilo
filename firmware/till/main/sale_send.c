// SPDX-License-Identifier: AGPL-3.0-or-later
#include "sale_send.h"

bool sale_send(const basket_t *sent, const sale_send_t *ops) {
    if (ops->draft(sent, ops->ctx)) return true;
    if (ops->lease_held(ops->ctx)) return false;   // the till's refusal, not the lease's: nothing to send again
    return ops->draft(sent, ops->ctx);             // the same basket, once the lease is taken again
}
