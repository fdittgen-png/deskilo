// SPDX-License-Identifier: AGPL-3.0-or-later
// #4460 (E09) -- the board's updates. Once the network is up it looks, now and then, for a signed manifest
// (CONFIG_DESKILO_OTA_MANIFEST_URL); a manifest whose signature no key of the trust list verifies, or that this board refuses
// (update_manifest.h), is left alone. An accepted one has its image written into the inactive slot while the board goes on
// working, judged whole, and only then chosen as the boot slot, and only when nothing of money or the screen is in flight
// (update_controller.h). After the restart the new image must prove itself within bounded attempts (boot_health.h), else the
// board goes back to the image it came from. A build without a trusted key (any build without the development switch)
// never looks.
#pragma once
#include <stdbool.h>

#include "update_controller.h"

// What may hold a restart into a new image, filled by the board's owner of those states (main.c).
typedef void (*ota_guard_fn)(up_guard_t *g);

// At start, before anything reads the slot: whether this image is on trial (just updated, not yet accepted).
void ota_boot(void);
// The image's own checks, once the screens are up: the records readable, the display and the input running. An image not
// on trial is marked working as before; one on trial waits for the server (ota_server_answered) within the bounded
// attempts, and goes back to the image it came from when a check fails or no answer comes.
void ota_local_checks(bool records_readable, bool display_up, bool input_running);
// The server answered an authenticated read (a refusal of the board is still an answer).
void ota_server_answered(void);
// Starts looking for updates (the network is up); [guard] says what holds a restart.
void ota_start(ota_guard_fn guard);
