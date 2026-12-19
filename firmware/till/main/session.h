// SPDX-License-Identifier: AGPL-3.0-or-later
// #4457 (E06) -- the till's session on the board: opened with its float, cash in and out with a reason, counted (by
// denomination or as a total) and closed, then the day closed. The server holds the session and its rules (the blind
// count, the reasons, the paid-out limit, the denominations); the board keeps each change it asks for -- its request id
// and its values -- in flash BEFORE the request leaves (pending.c), so an answer lost to a timeout or a power cut is
// asked again as the same request and never acts twice. While such an answer is unknown the board stays `uncertain` and
// takes no other cash action. No ESP-IDF in here: the host tests use it.
#pragma once
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#define SESSION_MAX_DEN 16       // the notes and coins a board counts in (the largest first, as the server lists them)
#define SESSION_MAX_REASONS 8    // the reasons a board offers
#define SESSION_ARGS_MAX 768     // the largest command a board sends for a session (the attempt's arguments, as JSON)
#define SESSION_MAX_PIECES 999999   // the most of one note or coin a count names (the server's six digits)
#define SESSION_MAX_AMOUNT 99999999999LL   // the most a float, an entry or a count is, in minor units (11 digits)

typedef enum {
    SS_LOADING,          // the session not read yet
    SS_CLOSED,           // the till has no open session
    SS_OPEN,             // the till's session is open
    SS_PENDING_OPEN,     // an open sent, its answer not here yet
    SS_PENDING_ENTRY,    // a cash entry sent
    SS_PENDING_CLOSE,    // a close (or a day close) sent
    SS_CLOSED_CONFIRMED, // the server closed it: the expected, counted and difference shown
    SS_REFUSED,          // the server refused the last change: nothing was done
    SS_UNCERTAIN,        // the answer of a change is unknown: asked again, the same request, before anything else
} session_state_t;

typedef enum { SA_NONE, SA_OPEN, SA_ENTRY, SA_CLOSE, SA_DAY } session_action_t;
// What the screen asks the network task: a change (SA_*), or one of these.
enum { SC_RELOAD = 10, SC_RETRY, SC_ACK, SC_EXPECTED };

typedef struct { int64_t value; int32_t count; } session_den_t;

// A change asked of the server, kept in flash before it is sent. Holds no password or token.
typedef struct {
    uint8_t action;              // session_action_t
    uint8_t n_den;
    char request_id[37];
    char session_id[37];         // an entry's or a close's session
    char kind[9];                // an entry's: paid_in or paid_out
    char reason[41];             // an entry's reason, or a close's difference's ("" for none)
    char business_date[11];      // a day close's day, as the server named it
    char workspace[37];          // the binding: asked again only in the business it was made in
    int64_t amount_minor;        // the float, the entry or the counted cash
    session_den_t den[SESSION_MAX_DEN];
} session_attempt_t;

// What the screen hands the network task for a change.
typedef struct {
    uint8_t cmd;                 // SA_* or SC_*
    uint8_t n_den;
    char kind[9];
    char reason[41];
    int64_t amount_minor;
    session_den_t den[SESSION_MAX_DEN];
} session_form_t;

enum { SR_PAID_IN = 1, SR_PAID_OUT = 2, SR_DIFFERENCE = 4 };
typedef struct { char code[41]; char name[48]; uint8_t uses; } session_reason_t;

// The till as the board reads it (counter_board_session_v1).
typedef struct {
    bool blind;                  // counted blind: the expected cash is not shown before the close
    bool by_den;                 // the float and the count by denomination
    char currency[4];
    char business_date[11];
    int n_den;
    int64_t den[SESSION_MAX_DEN];
    int n_reasons;
    session_reason_t reasons[SESSION_MAX_REASONS];
    bool open;
    char session_id[37];
    int64_t float_minor;
} session_till_t;

// What the screen shows of the session: a copy, taken under the network task's lock.
typedef struct {
    uint8_t state;               // session_state_t
    uint8_t action;              // the change pending, refused or uncertain (session_action_t)
    session_till_t till;
    bool has_expected;
    int64_t expected_minor;
    bool needs_reason;           // the close was refused for its difference's reason: counted again with one
    int64_t counted_minor, closed_expected_minor, difference_minor;   // the close's answer
    bool has_day;
    char day_number[32];
    int day_sessions;
    int64_t day_sales_minor, day_differences_minor;
    char refusal[48];            // the server's code and reason of the last refusal
} session_t;

typedef enum { SO_DONE, SO_REFUSED, SO_UNCERTAIN } session_outcome_t;
typedef enum { SE_OK, SE_STATE, SE_SHAPE, SE_REASON, SE_PAYMENT } session_err_t;

void session_init(session_t *s);
// A change kept in flash from before a restart: its answer is asked again before anything else.
void session_restore(session_t *s, const session_attempt_t *kept);
// [json] the answer of counter_board_session_v1 into [out]; false when it is not one.
bool session_read_till(const char *json, session_till_t *out);
// The till as read: the session follows it, unless a change waits for its answer ([has_attempt]).
void session_loaded(session_t *s, const session_till_t *t, bool has_attempt);

// Each begins a change into [a] (kept, then sent, by the caller): SE_OK, or why nothing is begun. [request_id] a new
// one, [workspace] the business the board serves.
session_err_t session_begin_open(session_t *s, const session_form_t *f, const char *request_id, const char *workspace, session_attempt_t *a);
session_err_t session_begin_entry(session_t *s, const session_form_t *f, const char *request_id, const char *workspace, session_attempt_t *a);
// [payment_kept]: a sale's payment is kept and not settled, so the session is not closed under it.
session_err_t session_begin_close(session_t *s, const session_form_t *f, bool payment_kept, const char *request_id,
                                  const char *workspace, session_attempt_t *a);
session_err_t session_begin_day(session_t *s, const char *request_id, const char *workspace, session_attempt_t *a);
// The kept change could not be written: nothing was sent, the session is as it was.
void session_not_kept(session_t *s);

// The command's name and its arguments as JSON into [out]: the length, or -1 when [cap] does not hold them whole.
const char *session_op(const session_attempt_t *a);
int session_args(const session_attempt_t *a, char *out, int cap);
// What an answer proves: [status] the HTTP status the board's call answered (200 done, 400 a refusal with its code, -1
// none), [body] the answer. Done only for an answer whose scope names [a]'s request; any other success is uncertain.
session_outcome_t session_classify(int status, const char *body, const session_attempt_t *a, char *why, int why_cap);
// The answer applied: done moves the session on ([text] the answer), refused leaves it as it was, the change forgotten
// ([text] the refusal's words, session_classify's [why]); uncertain keeps the change for asking again.
void session_answer(session_t *s, const session_attempt_t *a, session_outcome_t o, const char *text);
// Asking again about an uncertain change: true when there is one to send again (the same request).
bool session_retry(session_t *s, bool has_attempt);
// A refusal or a close's figures read: the summary again.
void session_ack(session_t *s);
// [json] the answer of counter_board_session_expected_v1: its expected cash into [out]; false when it is not one.
bool session_read_expected(const char *json, int64_t *out);
// The expected cash, when the server tells it (not while counted blind).
void session_expected(session_t *s, bool known, int64_t expected_minor);
// The sum of a count by denomination; -1 when a value or a count is out of range.
int64_t session_den_total(const session_den_t *den, int n);
// Whether a cash action may be begun now: never while a change waits for its answer.
bool session_busy(const session_t *s);

// ---- the kept change in flash: a blob of a fixed size, marked and checked ----
#define SESSION_BLOB (4 + (int)sizeof(session_attempt_t) + 4)
int session_attempt_encode(const session_attempt_t *a, uint8_t *out, size_t cap);
bool session_attempt_decode(const uint8_t *blob, size_t n, session_attempt_t *out);

// ---- #4457 the close, reset and rebinding guard: what a board keeps that its setup must outlive. #4459 adds its
// unsent sales to the same predicate. ----
typedef struct {
    bool payment_kept;           // a sale's payment kept and not settled (pending.c)
    bool session_change_kept;    // a session's change kept and its answer unknown
    bool session_open;           // the till's session open on this board
    int unsent;                  // #4459: sales made offline and not sent yet
} till_guard_t;
typedef enum { TG_NONE, TG_PAYMENT, TG_SESSION_CHANGE, TG_SESSION_OPEN, TG_UNSENT } till_guard_why_t;
till_guard_why_t till_guard(const till_guard_t *g);
