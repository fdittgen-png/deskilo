// SPDX-License-Identifier: AGPL-3.0-or-later
// The hello a board says on its USB link (usb_link_mux.h, stream 0): who it is (its id and firmware), where it stands
// with its installation (its link: to be connected, waiting for approval, asking for a cashier, selling), and, once the
// first screen of its use has been drawn, that it is ready: the use that screen is for and the revision of the settings
// it started with (the `rev` the app wrote beside them; 0 when none). The app finishes an install only on a ready hello
// from the board it wrote. No ESP-IDF in here: the host tests use it.
#pragma once
#include <stdbool.h>
#include <stddef.h>

#include "enroll.h"

typedef struct {
    const char *id;        // the board's id (device.h)
    const char *fw;        // its firmware's version
    const char *link;      // ulh_link_name(...); NULL before the board knows it
    const char *role;      // the use of the first screen drawn; NULL until it is drawn
    int rev;               // the settings' revision, with [role]
} ulh_t;

// The hello's JSON into [out] (NUL-terminated): its length, or 0 when it does not fit or [h] names no id. A value with a
// character other than a letter, a digit, '.', '_' or '-' is never written (the hello needs no escaping): a bad id gives
// no hello, a bad firmware, link or use leaves its field out.
size_t ulh_write(const ulh_t *h, char *out, size_t cap);

// The link's name in the hello: "enroll", "pending", "asking" or "selling".
const char *ulh_link_name(link_t link);
