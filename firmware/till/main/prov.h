// SPDX-License-Identifier: AGPL-3.0-or-later
// #4466 -- a board that is not set up offers a local setup link: its own Wi-Fi access point ("DESKILO-<id>"), opened by
// ESP-IDF's provisioning protocol with Security 2 (SRP6a with the proof of possession shown only in its QR code, then
// AES-GCM). The app that scanned the QR joins the access point, hands the board one network through the protocol's own
// endpoint and the installation and the owner's connection code through PROV_SETUP_ENDPOINT (prov_setup.h). Once the
// board joined that network the setup is kept (cfg_save_setup) and the board starts again, set up; it presents the code
// itself and its owner chooses its use in the app. Nothing is kept from a network the board could not join. The ESP32
// boards have no room for Bluetooth beside the screen and TLS, so the link is their access point; a board whose Wi-Fi is
// a companion chip (the CrowPanel P4) offers none yet (prov_available).
#pragma once
#include <stdbool.h>

#include "esp_err.h"

// Opens the link named [service] with the proof [pop] (prov_pop.h); [on_state] tells the screen what happens (may be NULL).
typedef enum { PROV_OPEN, PROV_JOINING, PROV_JOIN_FAILED, PROV_DONE, PROV_REFUSED } prov_state_t;
esp_err_t prov_start(const char *service, const char *pop, void (*on_state)(prov_state_t s));
// Whether this board can offer the link at all (its own Wi-Fi radio); false: no link, and its QR names no proof.
bool prov_available(void);
