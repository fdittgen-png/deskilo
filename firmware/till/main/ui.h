// SPDX-License-Identifier: AGPL-3.0-or-later
// #4453/#4456 -- the screens, behind a port: the board wires it to its command queue and its factory reset, the host tests
// to a recorder.
#pragma once
#include <stdint.h>
#include "lvgl.h"
#include "board.h"
#include "till_types.h"
#include "board_layout.h"

typedef struct {
    void (*send)(int kind, int index, int64_t value);   // a tap: CMD_* with its key index, or the cash given for CMD_CASH
    // the settings' long press: false when the board keeps its setup, [why] saying so (#4455: a payment not settled yet)
    bool (*factory_reset)(char *why, int cap);
    bool (*raw_touch)(int *rx, int *ry);               // the raw touch, for calibrating
    void (*save_cal)(const touch_cal_t *cal);          // a calibration taken: applied and kept
    void (*layout)(board_layout_t *out);               // #4589 the published layout the board holds, copied
    void (*session)(const session_form_t *f);          // #4457 a change of the till's session, or a reload, retry, ...
} ui_port_t;

void ui_init(const ui_port_t *port);
void ui_build_not_set_up(void);
void ui_build_till(void);
void ui_build_roll(void);
void ui_build_tag(void);   // #4472
void ui_build_seat(void);   // #4473
const char *ui_seat_code(void);   // #4473
void ui_build_kiosk(void);   // #4761
// #4761 -- the space code of the place whose card is open on the kiosk ("" while none is): the host tests read it.
const char *ui_kiosk_code(void);
// #4761 -- opens the card of the kiosk's place [i] (as a tap on its tile does): the host tests drive it.
void ui_kiosk_open(int i);
// Shows [state]: the keys, the basket, the roll, the payment's phase and the cash count.
void ui_refresh(const shared_t *state);
// The touch calibration: four crosses, touched one after the other; the result goes to the port's save_cal.
void ui_calibrate(void);
// #4474 -- the pairing code over everything: the QR of [payload] and the fingerprint [fp] to compare by eye. Shown again
// while it is up, it closes (BOOT pressed again, or a tap on a touch board).
void ui_toggle_pairing(const char *payload, const char *fp, const char *readable);
bool ui_pairing_shown(void);
// #4457 -- the till drawer's panel (session_ui.c): opened by hand from the settings, or by itself while the till is not
// open; the host tests open it too.
void ui_session_open(void);
