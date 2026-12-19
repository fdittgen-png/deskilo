// SPDX-License-Identifier: AGPL-3.0-or-later
// #4457 (E06) -- the till drawer's panel (session_ui.c), drawn by the till's screen (ui.c).
#pragma once
#include "ui.h"

// Shows [cp]'s session: the panel follows it, opening by itself while the till is not open. [port] carries the forms.
void session_ui_refresh(const shared_t *cp, const ui_port_t *port);
// The panel opened by hand (the settings' Drawer button).
void session_ui_show(void);
