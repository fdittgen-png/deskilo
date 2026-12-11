// SPDX-License-Identifier: AGPL-3.0-or-later
// #4519 -- the hardware random source for the host tests: a fixed sequence, and how often it was drawn from.
#pragma once
#include <stddef.h>
void esp_fill_random(void *buf, size_t len);
int esp_random_host_draws(void);
