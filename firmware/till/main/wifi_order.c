// SPDX-License-Identifier: AGPL-3.0-or-later
#include "wifi_order.h"
#include <string.h>

void wifi_order_init(wifi_order_t *o, int n) {
    memset(o, 0, sizeof *o);
    o->n = n < 0 ? 0 : n > WIFI_NETS ? WIFI_NETS : n;
}

int wifi_order_failed(wifi_order_t *o) {
    if (o->n <= 1) return 0;
    if (++o->fails >= WIFI_TRIES) {
        o->fails = 0;
        o->current = (o->current + 1) % o->n;
    }
    return o->current;
}

void wifi_order_up(wifi_order_t *o) {
    o->fails = 0;
    o->ever_up = true;
}

int wifi_nets_known(const wifi_net_t in[WIFI_NETS], wifi_net_t out[WIFI_NETS]) {
    int n = 0;
    for (int i = 0; i < WIFI_NETS; i++)
        if (in[i].ssid[0]) out[n++] = in[i];
    for (int i = n; i < WIFI_NETS; i++) memset(&out[i], 0, sizeof out[i]);
    return n;
}
