// SPDX-License-Identifier: AGPL-3.0-or-later
// #4457 (E06) -- the till's session on the board's network task: read from the server, each change kept in flash and
// then sent under the cashier's lease (session.h), an answer that is lost asked again as the same request, and what the
// board keeps told to the reset and rebinding guard. The screen sees a copy through [publish].
#pragma once
#include <stdbool.h>
#include "session.h"

typedef struct {
    void (*publish)(const session_t *s);   // the session as the screen shows it (copied under the screen's lock)
    bool (*lease_held)(void);              // after a refused lease: false when the board asked for a cashier again
} session_run_port_t;

// Once the till sells: the change kept from before a restart, then the till's session read and shown.
void session_run_start(const session_run_port_t *port);
// A form the screen sent (SA_* a change, SC_* reload, retry, acknowledge or the expected cash).
void session_run_command(const session_form_t *f);
// An idle tick of the network task: an uncertain change asked again now and then, a session not read yet read again.
void session_run_tick(void);
// Whether the board keeps a session's change whose answer is unknown (the update guard holds a restart for it).
bool session_run_kept(void);
// The guard for a reset or a rebinding (till_guard): a payment kept, a session's change kept, the session open.
till_guard_why_t session_run_setup_guard(void);
// What the guard keeps, in words (a payment's own words are the caller's: it names the amount).
const char *session_run_guard_words(till_guard_why_t why);
