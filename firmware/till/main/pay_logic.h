// SPDX-License-Identifier: AGPL-3.0-or-later
// #4456 (E05) -- the payment's rules with no hardware in them, so the host tests run them as the board does: money read from
// the wire without a float, the server's answer to a finalize classified (done, refused before commit, or uncertain), and
// the order of a payment (kept in flash first, sent only then).
#pragma once
#include <stdbool.h>
#include <stdint.h>

typedef enum { PAY_DONE, PAY_REFUSED, PAY_UNCERTAIN, PAY_NOT_STARTED } pay_result_t;

// A decimal string ("1250", "-30") or an exact integer JSON number as minor units; anything else is refused.
bool pay_minor_from_json(const void *cjson_item, int64_t *out);

// #4454 terminal_response_scope -- what an answer must name to be this board's own: the adapter writes the call's `scope`
// (the lease's workspace, the board, the request, the receipt and the revision it expected) into every draft and finalize
// answer, and the answer's own receipt and currency come from the database. [receipt_id] NULL or "" when none was sent (a
// first draft), [revision] -1 when none was sent, [currency] NULL when the board does not know it yet.
typedef struct {
    const char *workspace, *device, *request_id, *receipt_id;
    int revision;
    const char *currency;
} pay_scope_t;

// True when [result] (a cJSON answer) is the answer to [want]; otherwise what differs into [why]: scope, workspace, device,
// request, receipt, revision or currency.
bool pay_scope_ok(const void *result, const pay_scope_t *want, char *why, int why_cap);

// What a finalize answer proves: [status] the HTTP status (-1: none), [body] the answer, [want] the payment asked for.
// Done only for a number in an answer whose scope, receipt and currency are the payment's; any other success is uncertain.
pay_result_t pay_classify(int status, const char *body, const pay_scope_t *want, char *number, int number_cap, char *why, int why_cap);

// Enough cash for the total, both in minor units of one currency; the change into [change].
bool pay_cash_enough(int64_t due, int64_t given, int64_t *change);

// One payment, in its order: [save] the attempt (0 = kept), and only then [send] it. A failed save sends nothing.
typedef int (*pay_save_fn)(const void *attempt);
typedef pay_result_t (*pay_send_fn)(const void *attempt, char *number, int number_cap, char *why, int why_cap);
pay_result_t pay_run(const void *attempt, pay_save_fn save, pay_send_fn send, char *number, int number_cap, char *why, int why_cap);
