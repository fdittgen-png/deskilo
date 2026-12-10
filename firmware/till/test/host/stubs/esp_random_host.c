// SPDX-License-Identifier: AGPL-3.0-or-later
#include "esp_random.h"

static unsigned s_state = 0x2545F491u;
static int s_draws;
void esp_fill_random(void *buf, size_t len) {
    unsigned char *b = buf;
    for (size_t i = 0; i < len; i++) { s_state = s_state * 1103515245u + 12345u; b[i] = (unsigned char)(s_state >> 16); }
    s_draws++;
}
int esp_random_host_draws(void) { return s_draws; }
