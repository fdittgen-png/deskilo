// SPDX-License-Identifier: AGPL-3.0-or-later
// #4472 -- a board without touch takes its connection code over USB: a line "code XXXX-XXXX-XXXX" on the console
// (tools/till_code.py), sent to the network task as the touch keypad sends it (CMD_CODE).
#pragma once
#include <stdint.h>

void serial_code_start(void (*send)(int kind, int index, int64_t value));
