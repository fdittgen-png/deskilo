// SPDX-License-Identifier: AGPL-3.0-or-later
// #4457 (E06) -- the till's session on the network task (session_run.h): the rules are session.c's, the flash is
// pending.c's, the calls go through the board's lease (net.c).
#include "session_run.h"
#include <stdio.h>
#include <string.h>
#include "cfg.h"
#include "net.h"
#include "pending.h"
#include "strings.h"
#include "trace.h"

#define RETRY_TICKS 10    // idle ticks between two asks about an uncertain change
#define RELOAD_TICKS 15   // idle ticks between two reads of a session not read yet
#define ANSWER_MAX 1024   // what the board keeps of a change's answer: the session's ids and figures, never a report

static session_run_port_t s_port;
static session_t s_s;
static session_attempt_t s_kept;
static bool s_has_kept, s_started;
static int s_idle;

static void publish(void) { if (s_port.publish) s_port.publish(&s_s); }

// A kept change is asked again only in the business it was made in.
static bool kept_here(void) { return s_has_kept && !strcmp(s_kept.workspace, g_cfg.workspace); }

static void read_till(void) {
    const char *answer = "";
    int st = api_command_json("session", NULL, &answer);
    session_till_t t;
    if (st == 200 && session_read_till(answer, &t)) {
        session_loaded(&s_s, &t, s_has_kept);
        if (session_open_kept() != t.open && session_open_keep(t.open) != ESP_OK) trace("session: whether it is open not kept");
        if (s_has_kept && !kept_here()) snprintf(s_s.refusal, sizeof s_s.refusal, "binding");
    } else {
        trace("session: not read (%d)", st);
        if (st == 401 && s_port.lease_held) s_port.lease_held();
    }
    publish();
}

// Sends the kept change, the same request every time, and applies what its answer proves.
static void send_kept(void) {
    if (!kept_here()) { s_s.state = SS_UNCERTAIN; publish(); return; }   // another business's: it waits for that one
    publish();   // pending: the screen shows it on its way
    char args[SESSION_ARGS_MAX];
    if (session_args(&s_kept, args, sizeof args) < 0) {   // never, for a change the board began; never sent in part
        trace("session: %s too large, not sent", session_op(&s_kept));
        session_forget();
        s_has_kept = false;
        session_not_kept(&s_s);
        publish();
        return;
    }
    const char *answer = "";
    int st = api_command_json(session_op(&s_kept), args, &answer);
    if (st == -2) {   // nothing left the board
        session_forget();
        s_has_kept = false;
        session_not_kept(&s_s);
        publish();
        return;
    }
    char why[48], text[ANSWER_MAX];
    session_outcome_t o = session_classify(st, answer, &s_kept, why, sizeof why);
    snprintf(text, sizeof text, "%s", o == SO_DONE ? answer : why);
    trace("session: %s %.8s -> %s %s", session_op(&s_kept), s_kept.request_id, o == SO_DONE ? "done" : o == SO_REFUSED ? "refused" : "unknown", why);
    session_attempt_t sent = s_kept;
    if (o != SO_UNCERTAIN) {
        // the answer is the server's: the change is forgotten (a cut before this asks again and gets the same answer)
        if (session_forget() != ESP_OK) trace("session: the change is settled but still kept");
        else s_has_kept = false;
    }
    session_answer(&s_s, &sent, o, text);
    if (o == SO_DONE && session_open_keep(s_s.till.open) != ESP_OK) trace("session: whether it is open not kept");
    publish();
    if (o == SO_UNCERTAIN && st == 401 && s_port.lease_held) s_port.lease_held();
    if (s_s.state == SS_LOADING || (o == SO_DONE && !s_s.till.currency[0])) read_till();   // moved elsewhere, or never read
}

void session_run_start(const session_run_port_t *port) {
    s_port = *port;
    session_init(&s_s);
    s_has_kept = session_kept(&s_kept);
    if (s_has_kept) {
        trace("restart with a session change kept (%s %.8s)", session_op(&s_kept), s_kept.request_id);
        session_restore(&s_s, &s_kept);
    }
    s_started = true;
    read_till();
    if (s_has_kept && kept_here() && session_retry(&s_s, true)) send_kept();
}

static void begun(session_err_t e) {
    if (e == SE_OK) {
        if (session_keep(&s_kept) != ESP_OK) {   // not kept: never sent
            trace("session: the change could not be kept, not sent");
            session_not_kept(&s_s);
            publish();
            return;
        }
        s_has_kept = true;
        send_kept();
        return;
    }
    snprintf(s_s.refusal, sizeof s_s.refusal, "%s", e == SE_PAYMENT ? "payment" : e == SE_REASON ? "reason" : e == SE_SHAPE ? "shape" : "state");
    publish();
}

void session_run_command(const session_form_t *f) {
    if (!s_started) return;
    char id[37];
    switch (f->cmd) {
        case SC_RELOAD: read_till(); return;
        case SC_RETRY: if (kept_here() && session_retry(&s_s, true)) send_kept(); return;
        case SC_ACK: session_ack(&s_s); publish(); return;
        case SC_EXPECTED: {
            if (s_s.state != SS_OPEN) return;
            char args[64];
            snprintf(args, sizeof args, "{\"session_id\":\"%s\"}", s_s.till.session_id);
            const char *answer = "";
            int st = api_command_json("session_expected", args, &answer);
            int64_t v = 0;
            bool known = st == 200 && session_read_expected(answer, &v);
            session_expected(&s_s, known, v);
            if (!known) snprintf(s_s.refusal, sizeof s_s.refusal, "%s", st == 400 ? "blind" : "unknown");
            publish();
            return;
        }
        default: break;
    }
    if (session_busy(&s_s) || s_has_kept) { publish(); return; }   // one change at a time, never beside an unknown one
    api_new_id(id);
    s_s.refusal[0] = 0;
    switch (f->cmd) {
        case SA_OPEN: begun(session_begin_open(&s_s, f, id, g_cfg.workspace, &s_kept)); break;
        case SA_ENTRY: begun(session_begin_entry(&s_s, f, id, g_cfg.workspace, &s_kept)); break;
        case SA_CLOSE:
            {
            pending_t p;
            begun(session_begin_close(&s_s, f, pending_load(&p), id, g_cfg.workspace, &s_kept));   // a kept payment is settled first
            }
            break;
        case SA_DAY: begun(session_begin_day(&s_s, id, g_cfg.workspace, &s_kept)); break;
        default: break;
    }
}

void session_run_tick(void) {
    if (!s_started) return;
    if (++s_idle < (s_s.state == SS_LOADING ? RELOAD_TICKS : RETRY_TICKS)) return;
    s_idle = 0;
    if (s_s.state == SS_LOADING) read_till();
    else if (s_s.state == SS_UNCERTAIN && kept_here() && session_retry(&s_s, true)) send_kept();
}

bool session_run_kept(void) {
    session_attempt_t a;
    return s_has_kept || session_kept(&a);
}

till_guard_why_t session_run_setup_guard(void) {
    pending_t p;
    till_guard_t g = {.payment_kept = pending_load(&p), .session_change_kept = session_run_kept(), .session_open = session_open_kept()};
    return till_guard(&g);
}

const char *session_run_guard_words(till_guard_why_t why) {
    return why == TG_SESSION_OPEN ? T(S_SS_RESET_OPEN) : why == TG_UNSENT ? T(S_SS_RESET_UNSENT) : T(S_SS_RESET_CHANGE);
}
