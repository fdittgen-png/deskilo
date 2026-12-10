// SPDX-License-Identifier: AGPL-3.0-or-later
// #4466 (E11) -- the networks a board knows, in the order it tries them: up to WIFI_NETS, the first the one it was given
// first. A network that does not answer WIFI_TRIES times running gives way to the next, the last to the first again; one
// that answers is tried first again after the next loss. A board that has never been online says so; the provisioning
// that hands it networks over the air is a later step of #4466. No ESP-IDF in here: the host tests use it.
#pragma once
#include <stdbool.h>

#define WIFI_NETS 3
#define WIFI_TRIES 3

typedef struct { char ssid[33]; char pass[65]; } wifi_net_t;

typedef struct {
    int n;          // the networks known (0..WIFI_NETS)
    int current;    // the one being tried
    int fails;      // its failed attempts running
    bool ever_up;   // whether any of them ever answered since the start
} wifi_order_t;

void wifi_order_init(wifi_order_t *o, int n);
// An attempt on the current network failed (or it was lost): the network to try now.
int wifi_order_failed(wifi_order_t *o);
// The current network answered.
void wifi_order_up(wifi_order_t *o);
// The networks of [in] that name one (an SSID), in order, into [out]; their number.
int wifi_nets_known(const wifi_net_t in[WIFI_NETS], wifi_net_t out[WIFI_NETS]);
