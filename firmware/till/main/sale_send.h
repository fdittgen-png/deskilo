// SPDX-License-Identifier: AGPL-3.0-or-later
// #4519 (E05) -- a draft sent under the cashier's lease. Refused because the lease ended, the board asks for a cashier
// again and waits until one takes it (lease_held returns false once it was taken again), then sends the same basket
// once more. The basket is the caller's and is never emptied here: a lease that ends loses no key pressed. No ESP-IDF
// in here: the host tests use it.
#pragma once
#include <stdbool.h>
#include "basket.h"

typedef struct {
    bool (*draft)(const basket_t *sent, void *ctx);   // true when the server took the draft
    bool (*lease_held)(void *ctx);                    // false when the lease had ended and was taken again
    void *ctx;
} sale_send_t;

// Sends [sent]; true when a draft of it was taken.
bool sale_send(const basket_t *sent, const sale_send_t *ops);
