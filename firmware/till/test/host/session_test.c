// SPDX-License-Identifier: AGPL-3.0-or-later
// #4457 (E06) host tests of the till's session on the board (main/session.c):
//   the till read as the server answers it; an open, an entry and a close begun only where they may be, each kept and
//   sent as one request; terminal_cash_recovery -- a change whose answer is lost is kept in flash, found again after a
//   restart, asked again as the SAME request with the SAME payload, and blocks every other cash action meanwhile; the
//   largest command fits its buffer and one byte less does not; a kept blob one byte over is not read; a refusal changes
//   nothing; and the guard that keeps the board's setup while anything is kept or the session is open.
#include <stdio.h>
#include <string.h>
#include "session.h"

static int failed, passed;
#define CHECK(cond, what) do { if (cond) passed++; else { failed++; printf("FAIL %s (line %d)\n", what, __LINE__); } } while (0)

static const char *REQ = "5c5c5c5c-5c5c-4c5c-8c5c-5c5c5c5c5c5c";
static const char *REQ2 = "6d6d6d6d-6d6d-4d6d-8d6d-6d6d6d6d6d6d";
static const char *SES = "7e7e7e7e-7e7e-4e7e-8e7e-7e7e7e7e7e7e";
static const char *WS = "4a4a4a4a-4a4a-4a4a-8a4a-4a4a4a4a4a4a";

static const char *TILL_CLOSED =
    "{\"till_id\":\"x\",\"active\":true,\"currency\":\"EUR\",\"business_date\":\"2026-12-18\",\"blind_count\":true,"
    "\"by_denomination\":false,\"denominations\":[5000,2000,1000,500,200,100,50],"
    "\"reasons\":[{\"code\":\"change\",\"name\":null,\"processes\":[\"paid_in\",\"paid_out\"]},"
    "{\"code\":\"expense\",\"name\":null,\"processes\":[\"paid_out\"]},"
    "{\"code\":\"counting_error\",\"name\":null,\"processes\":[\"count_difference\"]},"
    "{\"code\":\"Bad Code\",\"name\":\"x\",\"processes\":[\"paid_in\"]}],\"session\":null}";

static session_form_t form(int cmd, int64_t amount, const char *kind, const char *reason) {
    session_form_t f;
    memset(&f, 0, sizeof f);
    f.cmd = (uint8_t)cmd;
    f.amount_minor = amount;
    snprintf(f.kind, sizeof f.kind, "%s", kind ? kind : "");
    snprintf(f.reason, sizeof f.reason, "%s", reason ? reason : "");
    return f;
}
static char done_body[256];
static const char *done(const char *req, const char *extra) {
    snprintf(done_body, sizeof done_body, "{%s%s\"scope\":{\"request_id\":\"%s\"}}", extra, extra[0] ? "," : "", req);
    return done_body;
}

static void read_till(void) {
    session_till_t t;
    CHECK(session_read_till(TILL_CLOSED, &t), "a closed till is read");
    CHECK(t.blind && !t.by_den && !t.open && !strcmp(t.currency, "EUR") && !strcmp(t.business_date, "2026-12-18"), "its rules and its day");
    CHECK(t.n_den == 7 && t.den[0] == 5000 && t.den[6] == 50, "its notes and coins, the largest first");
    CHECK(t.n_reasons == 3, "the reasons with a code; one that is not a code is left out");
    CHECK(t.reasons[0].uses == (SR_PAID_IN | SR_PAID_OUT) && t.reasons[2].uses == SR_DIFFERENCE, "each reason with its uses");
    const char *open = "{\"currency\":\"EUR\",\"business_date\":\"2026-12-18\",\"blind_count\":false,\"by_denomination\":true,"
                       "\"denominations\":[],\"reasons\":[],\"session\":{\"id\":\"7e7e7e7e-7e7e-4e7e-8e7e-7e7e7e7e7e7e\",\"float_minor\":\"5000\"}}";
    CHECK(session_read_till(open, &t) && t.open && t.float_minor == 5000 && !strcmp(t.session_id, SES) && !t.blind && t.by_den,
          "an open till: its session and its float");
    CHECK(!session_read_till("{\"currency\":\"EUR\",\"session\":{\"id\":\"nope\"}}", &t), "a session without an id is no answer");
    CHECK(!session_read_till("{\"currency\":\"EUR\"}", &t), "an answer without its session is no answer");
    CHECK(!session_read_till("[1]", &t) && !session_read_till("{not json", &t), "anything else is no answer");
    int64_t e = 0;
    CHECK(session_read_expected("{\"expected_minor\":5700,\"float_minor\":5000}", &e) && e == 5700, "the expected cash read");
    CHECK(!session_read_expected("{\"expected_minor\":57.5}", &e) && !session_read_expected("null", &e), "never a figure that is not one");
    CHECK(session_read_till("{\"currency\":\"EUR\",\"session\":null}", &t) && t.blind, "a till that does not say is counted blind");
    // more values and reasons than the board keeps: the first ones, never past its arrays
    char many[2048] = "{\"currency\":\"EUR\",\"session\":null,\"denominations\":[";
    for (int i = 0; i < 30; i++) snprintf(many + strlen(many), sizeof many - strlen(many), "%s%d", i ? "," : "", 1000 - i);
    strcat(many, "],\"reasons\":[");
    for (int i = 0; i < 12; i++) snprintf(many + strlen(many), sizeof many - strlen(many), "%s{\"code\":\"r%d\",\"processes\":[\"paid_in\"]}", i ? "," : "", i);
    strcat(many, "]}");
    CHECK(session_read_till(many, &t) && t.n_den == SESSION_MAX_DEN && t.n_reasons == SESSION_MAX_REASONS, "bounded to what the board keeps");
}

static void open_entry_close(void) {
    session_t s;
    session_attempt_t a;
    session_till_t t;
    char out[SESSION_ARGS_MAX], why[64];
    session_init(&s);
    session_form_t f = form(SA_OPEN, 5000, NULL, NULL);
    CHECK(session_begin_open(&s, &f, REQ, WS, &a) == SE_STATE, "nothing is opened before the till is read");
    session_read_till(TILL_CLOSED, &t);
    session_loaded(&s, &t, false);
    CHECK(s.state == SS_CLOSED, "a closed till");
    f = form(SA_ENTRY, 100, "paid_in", "change");
    CHECK(session_begin_entry(&s, &f, REQ, WS, &a) == SE_STATE, "no cash goes into a closed till");
    f = form(SA_OPEN, -1, NULL, NULL);
    CHECK(session_begin_open(&s, &f, REQ, WS, &a) == SE_SHAPE, "a float below zero is refused on the board");
    f = form(SA_OPEN, 5000, NULL, NULL);
    CHECK(session_begin_open(&s, &f, REQ, WS, &a) == SE_OK && s.state == SS_PENDING_OPEN, "open: the change begun");
    CHECK(session_args(&a, out, sizeof out) > 0 && !strcmp(out, "{\"request_id\":\"5c5c5c5c-5c5c-4c5c-8c5c-5c5c5c5c5c5c\",\"float_minor\":5000}")
          && !strcmp(session_op(&a), "session_open"), "the open's command");
    CHECK(session_busy(&s), "while it is on its way, no other action");
    CHECK(session_classify(200, done(REQ2, "\"session_id\":\"x\""), &a, why, sizeof why) == SO_UNCERTAIN, "another request's answer proves nothing");
    CHECK(session_classify(200, "{\"session_id\":\"x\"}", &a, why, sizeof why) == SO_UNCERTAIN, "nor does one without its scope");
    session_answer(&s, &a, session_classify(200, done(REQ, "\"session_id\":\"7e7e7e7e-7e7e-4e7e-8e7e-7e7e7e7e7e7e\""), &a, why, sizeof why),
                   done(REQ, "\"session_id\":\"7e7e7e7e-7e7e-4e7e-8e7e-7e7e7e7e7e7e\""));
    CHECK(s.state == SS_OPEN && !strcmp(s.till.session_id, SES) && s.till.float_minor == 5000, "opened: the session and its float");

    f = form(SA_ENTRY, 300, "paid_in", "expense");
    CHECK(session_begin_entry(&s, &f, REQ2, WS, &a) == SE_REASON, "a paid-in takes only a reason of cash in");
    f = form(SA_ENTRY, 0, "paid_out", "expense");
    CHECK(session_begin_entry(&s, &f, REQ2, WS, &a) == SE_SHAPE, "an entry of nothing is refused");
    f = form(SA_ENTRY, 300, "paid_out", "expense");
    CHECK(session_begin_entry(&s, &f, REQ2, WS, &a) == SE_OK, "a paid-out with its reason");
    CHECK(session_args(&a, out, sizeof out) > 0 && strstr(out, "\"session_id\":\"7e7e7e7e-7e7e-4e7e-8e7e-7e7e7e7e7e7e\",\"kind\":\"paid_out\",\"amount_minor\":300,\"reason\":\"expense\""),
          "the entry names the session, the kind, the amount and the reason");
    // a refusal: nothing was done, the change forgotten
    CHECK(session_classify(400, "{\"code\":\"DKL13\",\"details\":\"{\\\"reason\\\": \\\"above_limit\\\"}\"}", &a, why, sizeof why) == SO_REFUSED
          && !strcmp(why, "DKL13 above_limit"), "a refusal with its code and reason");
    session_answer(&s, &a, SO_REFUSED, why);
    CHECK(s.state == SS_REFUSED && !strcmp(s.refusal, "DKL13 above_limit"), "shown as refused");
    session_ack(&s);
    CHECK(s.state == SS_OPEN && !s.refusal[0], "and the session is as it was");

    f = form(SA_CLOSE, 5600, NULL, NULL);
    CHECK(session_begin_close(&s, &f, true, REQ, WS, &a) == SE_PAYMENT, "a session is not closed while a sale's payment is kept");
    CHECK(session_begin_close(&s, &f, false, REQ, WS, &a) == SE_OK, "the count of the drawer");
    session_answer(&s, &a, SO_REFUSED, "DKL13 difference_reason");
    CHECK(s.state == SS_OPEN && s.needs_reason, "a difference asks for its reason");
    CHECK(session_begin_close(&s, &f, false, REQ2, WS, &a) == SE_REASON, "counted again, the reason is needed");
    f = form(SA_CLOSE, 5600, NULL, "change");
    CHECK(session_begin_close(&s, &f, false, REQ2, WS, &a) == SE_REASON, "a reason of a count's difference");
    f = form(SA_CLOSE, 5600, NULL, "counting_error");
    CHECK(session_begin_close(&s, &f, false, REQ2, WS, &a) == SE_OK, "with it, the close");
    CHECK(session_args(&a, out, sizeof out) > 0 && strstr(out, "\"counted_minor\":5600,\"difference_reason\":\"counting_error\"}"), "the close's command");
    session_answer(&s, &a, SO_DONE, done(REQ2, "\"expected_minor\":\"5700\",\"counted_minor\":\"5600\",\"difference_minor\":\"-100\""));
    CHECK(s.state == SS_CLOSED_CONFIRMED && s.closed_expected_minor == 5700 && s.counted_minor == 5600 && s.difference_minor == -100
          && !s.till.open, "closed: the expected, the counted and the difference");
    CHECK(session_begin_day(&s, REQ, WS, &a) == SE_OK && !strcmp(session_op(&a), "day_close"), "then the day");
    CHECK(session_args(&a, out, sizeof out) > 0 && strstr(out, "\"business_date\":\"2026-12-18\""), "the day the server named");
    session_answer(&s, &a, SO_DONE, "{\"number\":\"Z-7\",\"sessions\":2,\"sales_total_minor\":\"12000\",\"differences_minor\":\"-100\",\"scope\":{}}");
    CHECK(s.state == SS_CLOSED && s.has_day && !strcmp(s.day_number, "Z-7") && s.day_sessions == 2 && s.day_sales_minor == 12000, "the day's summary");
    // the till moved elsewhere: read again
    session_loaded(&s, &t, false);
    f = form(SA_OPEN, 0, NULL, NULL);
    session_begin_open(&s, &f, REQ, WS, &a);
    session_answer(&s, &a, SO_REFUSED, "DKL12 already_open");
    CHECK(s.state == SS_LOADING, "a till opened elsewhere is read again");
}

static void by_denomination(void) {
    session_t s;
    session_attempt_t a;
    session_till_t t;
    char out[SESSION_ARGS_MAX];
    session_init(&s);
    session_read_till(TILL_CLOSED, &t);
    t.by_den = true;
    session_loaded(&s, &t, false);
    session_form_t f = form(SA_OPEN, 5500, NULL, NULL);
    CHECK(session_begin_open(&s, &f, REQ, WS, &a) == SE_SHAPE, "by denomination, a float without its count is refused");
    f.n_den = 2;
    f.den[0] = (session_den_t){5000, 1};
    f.den[1] = (session_den_t){500, 1};
    CHECK(session_begin_open(&s, &f, REQ, WS, &a) == SE_OK, "a float counted by denomination, adding up");
    CHECK(session_args(&a, out, sizeof out) > 0 && strstr(out, "\"float_minor\":5500,\"denominations\":{\"5000\":1,\"500\":1}}"), "sent with its count");
    session_init(&s);
    session_loaded(&s, &t, false);
    f.den[1] = (session_den_t){300, 1};
    f.amount_minor = 5300;
    CHECK(session_begin_open(&s, &f, REQ, WS, &a) == SE_SHAPE, "a value the till does not carry is refused");
    f.den[1] = (session_den_t){500, 2};
    CHECK(session_begin_open(&s, &f, REQ, WS, &a) == SE_SHAPE, "a count that does not add up is refused");
    f.den[1] = (session_den_t){500, SESSION_MAX_PIECES + 1};
    CHECK(session_den_total(f.den, 2) == -1, "past the most of one value, no total");
}

// terminal_cash_recovery
static void cash_recovery(void) {
    session_t s;
    session_attempt_t a, kept;
    session_till_t t;
    char sent[SESSION_ARGS_MAX], again[SESSION_ARGS_MAX], why[64];
    uint8_t blob[SESSION_BLOB + 1];
    session_init(&s);
    session_read_till("{\"currency\":\"EUR\",\"business_date\":\"2026-12-18\",\"reasons\":[{\"code\":\"change\",\"processes\":[\"paid_in\",\"paid_out\"]}],"
                      "\"session\":{\"id\":\"7e7e7e7e-7e7e-4e7e-8e7e-7e7e7e7e7e7e\",\"float_minor\":\"5000\"}}", &t);
    session_loaded(&s, &t, false);
    session_form_t f = form(SA_ENTRY, 2000, "paid_in", "change");
    CHECK(session_begin_entry(&s, &f, REQ, WS, &a) == SE_OK, "a paid-in begun");
    // kept BEFORE it is sent
    CHECK(session_attempt_encode(&a, blob, sizeof blob) == SESSION_BLOB, "the change kept as one blob");
    session_args(&a, sent, sizeof sent);
    // the answer is lost: uncertain, and every other cash action waits
    CHECK(session_classify(-1, NULL, &a, why, sizeof why) == SO_UNCERTAIN, "no answer is uncertain");
    CHECK(session_classify(401, "{}", &a, why, sizeof why) == SO_UNCERTAIN && !strcmp(why, "lease"), "a lease that ended is uncertain too");
    CHECK(session_classify(200, "{not json", &a, why, sizeof why) == SO_UNCERTAIN, "an unreadable answer is uncertain");
    session_answer(&s, &a, SO_UNCERTAIN, NULL);
    CHECK(s.state == SS_UNCERTAIN && session_busy(&s), "uncertain");
    f = form(SA_ENTRY, 100, "paid_out", "change");
    CHECK(session_begin_entry(&s, &f, REQ2, WS, &a) == SE_STATE, "no other entry while one is uncertain");
    f = form(SA_CLOSE, 7000, NULL, NULL);
    CHECK(session_begin_close(&s, &f, false, REQ2, WS, &a) == SE_STATE, "and no close");
    // the power is cut: after the restart the kept change is found and asked again, the same request and payload
    session_t after;
    session_init(&after);
    CHECK(session_attempt_decode(blob, SESSION_BLOB, &kept), "the kept change read back");
    session_restore(&after, &kept);
    session_loaded(&after, &t, true);
    CHECK(after.state == SS_UNCERTAIN && after.action == SA_ENTRY, "after a restart the change is uncertain until asked again");
    CHECK(session_retry(&after, true) && after.state == SS_PENDING_ENTRY, "asked again");
    session_args(&kept, again, sizeof again);
    CHECK(!strcmp(sent, again) && !strcmp(kept.request_id, REQ), "the same request with the same payload");
    session_answer(&after, &kept, session_classify(200, done(REQ, "\"replayed\":true"), &kept, why, sizeof why), done(REQ, "\"replayed\":true"));
    CHECK(after.state == SS_OPEN, "the server's first answer settles it, once");
    CHECK(!session_retry(&after, false), "nothing left to ask again");

    // a blob of another size, changed, or of another mark is never read
    CHECK(!session_attempt_decode(blob, SESSION_BLOB + 1, &kept), "a kept blob one byte over is not read");
    CHECK(!session_attempt_decode(blob, SESSION_BLOB - 1, &kept), "nor one byte short");
    blob[10] ^= 1;
    CHECK(!session_attempt_decode(blob, SESSION_BLOB, &kept), "nor a changed one");
    blob[10] ^= 1;
    blob[0] = 'X';
    CHECK(!session_attempt_decode(blob, SESSION_BLOB, &kept), "nor one of another mark");
    CHECK(session_attempt_encode(&a, blob, SESSION_BLOB - 1) == -1, "never written into less than its size");

    // the largest command: a close by sixteen values of nine digits, each counted to the most, with its reason
    session_attempt_t big;
    memset(&big, 0, sizeof big);
    big.action = SA_CLOSE;
    snprintf(big.request_id, sizeof big.request_id, "%s", REQ);
    snprintf(big.session_id, sizeof big.session_id, "%s", SES);
    memset(big.reason, 'z', 40);
    big.amount_minor = SESSION_MAX_AMOUNT;
    big.n_den = SESSION_MAX_DEN;
    for (int i = 0; i < SESSION_MAX_DEN; i++) big.den[i] = (session_den_t){999999999 - i, SESSION_MAX_PIECES};
    char buf[SESSION_ARGS_MAX];
    int len = session_args(&big, buf, sizeof buf);
    CHECK(len > 0 && len < SESSION_ARGS_MAX, "the largest command fits the board's buffer");
    CHECK(session_args(&big, buf, len + 1) == len, "in exactly its length and its end");
    CHECK(session_args(&big, buf, len) == -1, "and one byte less does not take it in part");
}

static void guard(void) {
    till_guard_t g = {0};
    CHECK(till_guard(&g) == TG_NONE, "nothing kept: the setup may go");
    g.session_open = true;
    CHECK(till_guard(&g) == TG_SESSION_OPEN, "an open session keeps the setup");
    g.unsent = 2;
    CHECK(till_guard(&g) == TG_UNSENT, "unsent sales keep it");
    g.session_change_kept = true;
    CHECK(till_guard(&g) == TG_SESSION_CHANGE, "a session's change kept keeps it");
    g.payment_kept = true;
    CHECK(till_guard(&g) == TG_PAYMENT, "a payment kept keeps it, said first");
}

int main(void) {
    read_till();
    open_entry_close();
    by_denomination();
    cash_recovery();
    guard();
    printf("session: %d passed, %d failed\n", passed, failed);
    return failed ? 1 : 0;
}
