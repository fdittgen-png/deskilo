// SPDX-License-Identifier: AGPL-3.0-or-later
// #4454/#4456 -- the terminal's calls to Deskilo: Wi-Fi, time, and, through the installation's embedded-till function, the
// board's connection (its code, then the owner's approval), the cashier it asks for, and under that cashier's lease the
// products of its till, a draft of the basket (priced by the server) and the roll of the open draft (#4519). The board
// signs in as nobody: it proves itself with its secret and its lease token, which lives in memory only. Every call is
// HTTPS; the server owns prices, tax and numbers.
#pragma once
#include "wifi_order.h"
#include <stdbool.h>
#include "esp_err.h"
#include "pending.h"
#include "profile.h"
#include <stdint.h>

#include "till_types.h"
#include "board_layout.h"

esp_err_t net_connect(const wifi_net_t *nets, int n);   // Wi-Fi (#4466: the first of [nets] that answers) and the time (TLS needs it)
bool net_online(void);
// #4519 -- the board's connection. The board presents the owner's [code] (normal, enroll.h) with its id and its secret's
// hash; true when the server took it, with the board's status ("pending_approval", "paired") in [status].
bool api_claim(const char *code, char *status, int status_cap, char *why, int cap);
// The board's status with the server; true with [status] when the server knows it, and the business and till it serves
// set from the answer. False with the server's reason in [why_reason] (pair_proof_invalid: a board to connect).
bool api_status(char *status, int status_cap, char *why_reason, int reason_cap);
// #4734 -- a board without a keypad asks for the code given for it, presenting its secret and its QR's one-time value
// [nonce]; true with [status] ("none", "pending_approval", "paired") when the server answered, else [why] says why.
bool api_offer(const char *nonce, char *status, int status_cap, char *why, int cap);
// #4734 -- the purpose the owner chose for this board, as the last status answer named it ("till", "price_tag",
// "seat_display", #4761 "kiosk"), or "" before one was read.
const char *api_purpose(void);
// #4472 a price tag's one item: 1 with it in [out], 0 when the owner chose none, 2 when the chosen item is no longer
// sold, -1 with the reason
int api_tag(tag_item_t *out, char *why_reason, int reason_cap);
// #4473 a seat display's place: 1 with it in [out], 0 when the owner chose none or it was removed, -1 with the reason
int api_seat(seat_state_t *out, char *why_reason, int reason_cap);
// #4761 a kiosk's level and its places: 1 with them in [out], 0 when the owner chose no level or it was removed, -1 with
// the reason
int api_kiosk(kiosk_t *out, char *why_reason, int reason_cap);
// Asks for a cashier with a new lease token (kept in memory only); true when the server took the request.
bool api_ask_cashier(char *why_reason, int reason_cap);
// Whether a cashier took the board: true once the lease's command answers. The server's reason otherwise.
bool api_leased(char *why_reason, int reason_cap);
// #4455 -- the payment the board keeps and has not settled ([request_id] NULL: none), reported so its owner sees it before
// removing the board and is not given a code for another till until it is settled. True when the server took it.
bool api_report_pending(const char *request_id, const char *receipt_id, int64_t amount_minor, const char *currency);
// The server's reason of the last refused command (operator_expired, operator_revoked, ...), consumed; empty when none.
const char *api_take_link_reason(void);
// #4589 [layout] (may be NULL): the published layout as the board draws it, its item keys mapped to [out]
int api_products(product_t *out, int max, board_layout_t *layout, profile_t *profile, char *why, int cap);
// Sends the basket as a draft (a new one, or the open one at [receipt_id]/[revision]); fills [out] with the server's priced lines.
bool api_draft(const basket_line_t *b, int n, roll_t *out, char *why, int cap);
void api_reset_draft(void);                                   // the next customer: the next basket starts a new draft
// Reads the newest open draft of the company into [out]; false with [why] empty when there is none.
bool api_roll(roll_t *out, char *why, int cap);
// #4457 -- [op] under the lease with [args_json] (NULL: none): as the board's other commands answer (200 the result, 400
// the server's refusal, 401 a lease that ended, -1 uncertain), -2 when nothing was sent; the answer in [*answer] until
// the next call.
int api_command_json(const char *op, const char *args_json, const char **answer);
// The server's refusal code of the last failed call (DKG01, a PostgREST code or the HTTP status).
const char *api_last_code(void);
// Sends the trace ring to Deskilo as a trace report of this board; the installation's operator reads it in the app.
bool api_report(const char *role, const char *failure_type, const char *failure_code);

#include "pay_logic.h"
// Pays receipt [p->receipt_id] at revision [p->revision] in cash: one tender of the SALE TOTAL (the change is the board's
// business). Sends exactly what [p] holds, so a retry is the same request.
pay_result_t api_finalize_cash(const pending_t *p, char *number, int number_cap, char *why, int cap);
// The draft's priced total and currency as the server answered them last (valid after api_draft returned true).
int64_t api_draft_total(void);
// A new random request id (UUID v4) into out[37].
void api_new_id(char *out);
