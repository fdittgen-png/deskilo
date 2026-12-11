// SPDX-License-Identifier: AGPL-3.0-or-later
// #4466 host tests of the networks a board tries (main/wifi_order.c) and of where they are kept (main/cfg.c):
//   one          -- a single network is tried again and again
//   gives_way    -- a network that does not answer WIFI_TRIES times running gives way to the next, the last to the first
//   answered     -- a network that answers starts its count again
//   kept         -- the networks are read in the order given, the unset ones skipped; a board set up with one keeps it
// Run: ./run.sh (exit 0 = all passed).
#include <stdio.h>
#include <string.h>
#include "cfg.h"
#include "nvs.h"
#include "wifi_order.h"

static int failed, passed;
#define CHECK(cond, what) do { if (cond) passed++; else { failed++; printf("FAIL %s:%d %s\n", __FILE__, __LINE__, what); } } while (0)

static void one(void) {
    wifi_order_t o;
    wifi_order_init(&o, 1);
    int moved = 0;
    for (int i = 0; i < 10; i++) moved |= wifi_order_failed(&o);
    CHECK(moved == 0, "a single network is tried again and again");
}

static void gives_way(void) {
    wifi_order_t o;
    wifi_order_init(&o, 3);
    for (int i = 0; i < WIFI_TRIES - 1; i++) CHECK(wifi_order_failed(&o) == 0, "the first network keeps its tries");
    CHECK(wifi_order_failed(&o) == 1, "then gives way to the second");
    for (int i = 0; i < WIFI_TRIES; i++) wifi_order_failed(&o);
    CHECK(o.current == 2, "the second to the third");
    for (int i = 0; i < WIFI_TRIES; i++) wifi_order_failed(&o);
    CHECK(o.current == 0, "and the last to the first again");
    CHECK(!o.ever_up, "none answered");
    wifi_order_init(&o, 9);
    CHECK(o.n == WIFI_NETS, "a board knows at most WIFI_NETS networks");
}

static void answered(void) {
    wifi_order_t o;
    wifi_order_init(&o, 2);
    for (int i = 0; i < WIFI_TRIES - 1; i++) wifi_order_failed(&o);
    wifi_order_up(&o);
    CHECK(o.ever_up && o.fails == 0, "an answer starts the count again");
    for (int i = 0; i < WIFI_TRIES - 1; i++) wifi_order_failed(&o);
    CHECK(o.current == 0, "so a short loss keeps the network that answered");
}

static void kept(void) {
    nvs_handle_t h;
    nvs_host_erase();
    nvs_open("deskilo", NVS_READWRITE, &h);
    nvs_set_str(h, "ssid", "Front");
    nvs_set_str(h, "wifi_pass", "front-key");
    nvs_set_str(h, "ssid3", "Back");
    nvs_set_str(h, "wifi_pass3", "back-key");
    cfg_load();
    CHECK(g_cfg.n_nets == 2, "two networks set, two read");
    CHECK(!strcmp(g_cfg.nets[0].ssid, "Front") && !strcmp(g_cfg.nets[0].pass, "front-key"), "the first is the one given first");
    CHECK(!strcmp(g_cfg.nets[1].ssid, "Back") && !g_cfg.nets[2].ssid[0], "the unset second is skipped, not tried");
    nvs_host_erase();
    nvs_set_str(h, "ssid", "Only");
    nvs_set_str(h, "wifi_pass", "only-key");
    cfg_load();
    CHECK(g_cfg.n_nets == 1 && !strcmp(g_cfg.nets[0].ssid, "Only"), "a board set up with one network keeps it");
    nvs_host_erase();
    cfg_load();
    CHECK(g_cfg.n_nets == 0 && !cfg_complete(), "a board with no network is not set up");
}

int main(void) {
    one();
    gives_way();
    answered();
    kept();
    printf("wifi_order: %d passed, %d failed\n", passed, failed);
    return failed ? 1 : 0;
}
