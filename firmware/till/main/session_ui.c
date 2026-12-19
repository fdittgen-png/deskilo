// SPDX-License-Identifier: AGPL-3.0-or-later
// #4457 (E06) -- the till drawer's panel over the till's keys, in the cash count's style: the session's summary (open or
// closed, the expected cash where it is shown, a close's figures, the day's summary), one cash movement with its reason,
// the float and the count (by denomination when the business counts so, with the till's own notes and coins), and the
// confirmation of what Deskilo answered. It opens by itself while the till is not open (nothing is sold then) and by hand
// from the settings. What a tap means goes out through the port as one form; nothing here talks to the server.
#include <stdio.h>
#include <string.h>
#include "money_text.h"
#include "session_ui.h"
#include "strings.h"

LV_FONT_DECLARE(till_font_16)
LV_FONT_DECLARE(till_font_20)

enum { M_SUMMARY, M_FLOAT, M_IN, M_OUT, M_COUNT };
#define KEY_GREEN 0x1B7F3B
#define MAX_TYPED 10000000000LL   // at most 11 digits typed: never an overflow

static const ui_port_t *s_p;
static lv_obj_t *s_panel, *s_title, *s_reasons;
static lv_obj_t *s_count_labels[SESSION_MAX_DEN];
static int s_mode;
static int s_form_state;   // the state a form was opened in: it gives way to the summary when the session moves
static bool s_by_hand;
static int s_dismissed = -1;   // the state the person closed the panel in: it stays closed until the state moves
static int64_t s_typed;
static int32_t s_counts[SESSION_MAX_DEN];
static char s_reason[41];
static session_t s_view;   // the session last shown
static uint32_t s_drawn;   // what the panel shows, as a signature: drawn again only when it changes

static void send(int cmd) {
    if (!s_p || !s_p->session) return;
    session_form_t f;
    memset(&f, 0, sizeof f);
    f.cmd = (uint8_t)cmd;
    const session_till_t *t = &s_view.till;
    bool by_den = t->by_den && (s_mode == M_FLOAT || s_mode == M_COUNT);
    if (by_den) {
        for (int i = 0; i < t->n_den && i < SESSION_MAX_DEN; i++) {
            if (s_counts[i] > 0) f.den[f.n_den++] = (session_den_t){t->den[i], s_counts[i]};
        }
        f.amount_minor = session_den_total(f.den, f.n_den);
    } else f.amount_minor = s_typed;
    if (s_mode == M_IN || s_mode == M_OUT) snprintf(f.kind, sizeof f.kind, "%s", s_mode == M_IN ? "paid_in" : "paid_out");
    snprintf(f.reason, sizeof f.reason, "%s", s_reason);
    s_p->session(&f);
}

static const char *reason_text(const session_reason_t *r) {
    if (!strcmp(r->code, "change")) return T(S_RSN_CHANGE);
    if (!strcmp(r->code, "expense")) return T(S_RSN_EXPENSE);
    if (!strcmp(r->code, "counting_error")) return T(S_RSN_COUNTING_ERROR);
    if (!strcmp(r->code, "other")) return T(S_RSN_OTHER);
    return r->name[0] ? r->name : r->code;
}
static const char *refusal_text(const char *code, char *buf, size_t cap) {
    if (!strcmp(code, "payment")) return T(S_SS_PAYMENT_FIRST);
    if (!strcmp(code, "reason")) return T(S_SS_CHOOSE_REASON);
    if (!strcmp(code, "shape")) return T(S_SS_SHAPE);
    if (!strcmp(code, "blind")) return T(S_SS_BLIND_REFUSED);
    if (!strcmp(code, "binding")) return T(S_SS_BINDING);
    snprintf(buf, cap, T(S_SS_REFUSED), code);
    return buf;
}

static lv_obj_t *btn(lv_obj_t *parent, const char *text, lv_event_cb_t cb, intptr_t arg, bool green) {
    lv_obj_t *b = lv_btn_create(parent);
    lv_obj_set_height(b, 46);
    if (green) lv_obj_set_style_bg_color(b, lv_color_hex(KEY_GREEN), 0);
    lv_obj_add_event_cb(b, cb, LV_EVENT_CLICKED, (void *)arg);
    lv_obj_t *l = lv_label_create(b);
    lv_label_set_text(l, text);
    lv_obj_center(l);
    return b;
}
static lv_obj_t *row(lv_obj_t *parent, int w, int h) {
    lv_obj_t *r = lv_obj_create(parent);
    lv_obj_set_size(r, w, h);
    lv_obj_set_style_pad_all(r, 2, 0);
    lv_obj_set_style_pad_gap(r, 6, 0);
    lv_obj_set_style_border_width(r, 0, 0);
    lv_obj_set_style_bg_opa(r, LV_OPA_TRANSP, 0);
    lv_obj_set_flex_flow(r, LV_FLEX_FLOW_ROW_WRAP);
    return r;
}

static uint32_t signature(const session_t *v);
static void close_panel(void) {
    if (s_panel && lv_obj_is_valid(s_panel)) lv_obj_del(s_panel);   // a screen built again took it with it
    s_panel = s_title = s_reasons = NULL;
    memset(s_count_labels, 0, sizeof s_count_labels);
    s_drawn = 0;
}
static void draw(void);

static void mode(int m) {
    s_mode = m;
    s_form_state = s_view.state;
    s_typed = 0;
    memset(s_counts, 0, sizeof s_counts);
    s_reason[0] = 0;
    draw();
}
static void cmd_cb(lv_event_t *e) {
    int cmd = (int)(intptr_t)lv_event_get_user_data(e);
    send(cmd);
    if (cmd < SC_RELOAD) mode(M_SUMMARY);   // a change sent: the summary shows it on its way
}
static void mode_cb(lv_event_t *e) { mode((int)(intptr_t)lv_event_get_user_data(e)); }
static void close_cb(lv_event_t *e) {
    s_by_hand = false;
    s_dismissed = s_view.state;
    s_mode = M_SUMMARY;
    close_panel();
}

// ---- the amount: typed on the keypad, or counted by denomination ----
static int64_t amount_now(void) {
    if (!(s_view.till.by_den && (s_mode == M_FLOAT || s_mode == M_COUNT))) return s_typed;
    int64_t t = 0;
    for (int i = 0; i < s_view.till.n_den && i < SESSION_MAX_DEN; i++) t += s_view.till.den[i] * s_counts[i];
    return t;
}
static void title_show(void) {
    if (!s_title) return;
    char m[40], t[96];
    money(m, sizeof m, amount_now(), s_view.till.currency);
    str_id_t id = s_mode == M_FLOAT ? S_SS_FLOAT : s_mode == M_IN ? S_SS_IN : s_mode == M_OUT ? S_SS_OUT : S_SS_COUNT;
    snprintf(t, sizeof t, T(id), m);
    if (s_mode == M_COUNT && s_view.needs_reason) {
        strncat(t, "\n", sizeof t - strlen(t) - 1);
        strncat(t, T(S_SS_NEED_REASON), sizeof t - strlen(t) - 1);
    }
    lv_label_set_text(s_title, t);
    for (int i = 0; i < SESSION_MAX_DEN; i++) {
        if (!s_count_labels[i]) continue;
        char v[40], line[64];
        money(v, sizeof v, s_view.till.den[i], "");
        snprintf(line, sizeof line, "%s x %ld", v, (long)s_counts[i]);
        lv_label_set_text(s_count_labels[i], line);
    }
}
static void key_cb(lv_event_t *e) {
    const char *k = lv_label_get_text(lv_obj_get_child(lv_event_get_target(e), 0));
    if (!strcmp(k, "C")) s_typed = 0;
    else if (s_typed < MAX_TYPED) for (const char *d = k; *d; d++) s_typed = s_typed * 10 + (*d - '0');
    title_show();
}
static void den_cb(lv_event_t *e) {
    int v = (int)(intptr_t)lv_event_get_user_data(e);
    int i = v >> 1;
    if (v & 1) { if (s_counts[i] < SESSION_MAX_PIECES) s_counts[i]++; }
    else if (s_counts[i] > 0) s_counts[i]--;
    title_show();
}
static void reason_cb(lv_event_t *e) {
    lv_obj_t *b = lv_event_get_target(e);
    int i = (int)(intptr_t)lv_event_get_user_data(e);
    snprintf(s_reason, sizeof s_reason, "%s", s_view.till.reasons[i].code);
    for (uint32_t k = 0; s_reasons && k < lv_obj_get_child_cnt(s_reasons); k++) lv_obj_clear_state(lv_obj_get_child(s_reasons, k), LV_STATE_CHECKED);
    lv_obj_add_state(b, LV_STATE_CHECKED);
}

static void keypad(void) {
    static const char *keys[] = {"7", "8", "9", "4", "5", "6", "1", "2", "3", "C", "0", "00"};
    for (int i = 0; i < 12; i++) {   // a 3 x 4 keypad on the right, as the cash count's
        lv_obj_t *b = lv_btn_create(s_panel);
        lv_obj_set_size(b, 62, 46);
        lv_obj_align(b, LV_ALIGN_TOP_RIGHT, -(2 - i % 3) * 68, (i / 3) * 52);
        lv_label_set_text(lv_label_create(b), keys[i]);
        lv_obj_add_event_cb(b, key_cb, LV_EVENT_CLICKED, NULL);
    }
}
static void counts(void) {
    lv_obj_t *list = lv_obj_create(s_panel);
    lv_obj_set_size(list, 264, 168);
    lv_obj_align(list, LV_ALIGN_TOP_LEFT, 0, 52);
    lv_obj_set_flex_flow(list, LV_FLEX_FLOW_COLUMN);
    lv_obj_set_style_pad_all(list, 2, 0);
    lv_obj_set_style_pad_gap(list, 4, 0);
    for (int i = 0; i < s_view.till.n_den && i < SESSION_MAX_DEN; i++) {
        lv_obj_t *r = row(list, 250, 44);
        lv_obj_clear_flag(r, LV_OBJ_FLAG_SCROLLABLE);
        s_count_labels[i] = lv_label_create(r);
        lv_obj_set_width(s_count_labels[i], 130);
        lv_obj_set_style_text_font(s_count_labels[i], &till_font_16, 0);
        lv_obj_t *minus = btn(r, "-", den_cb, (intptr_t)(i << 1), false), *plus = btn(r, "+", den_cb, (intptr_t)(i << 1 | 1), false);
        lv_obj_set_size(minus, 44, 38);
        lv_obj_set_size(plus, 44, 38);
    }
}
static void reasons(uint8_t use) {
    s_reasons = row(s_panel, s_view.till.by_den && s_mode == M_COUNT ? 190 : 264, 150);
    lv_obj_align(s_reasons, s_view.till.by_den && s_mode == M_COUNT ? LV_ALIGN_TOP_RIGHT : LV_ALIGN_TOP_LEFT, 0, 52);
    for (int i = 0; i < s_view.till.n_reasons; i++) {
        if (!(s_view.till.reasons[i].uses & use)) continue;
        lv_obj_t *b = btn(s_reasons, reason_text(&s_view.till.reasons[i]), reason_cb, i, false);
        lv_obj_set_style_bg_color(b, lv_color_hex(KEY_GREEN), LV_STATE_CHECKED);
        if (!strcmp(s_reason, s_view.till.reasons[i].code)) lv_obj_add_state(b, LV_STATE_CHECKED);
    }
}

static void form(void) {
    s_title = lv_label_create(s_panel);
    lv_label_set_long_mode(s_title, LV_LABEL_LONG_WRAP);
    lv_obj_set_width(s_title, 264);
    lv_obj_set_style_text_font(s_title, &till_font_20, 0);
    lv_obj_align(s_title, LV_ALIGN_TOP_LEFT, 0, 0);
    bool by_den = s_view.till.by_den && (s_mode == M_FLOAT || s_mode == M_COUNT);
    if (by_den) counts(); else keypad();
    if (s_mode == M_IN) reasons(SR_PAID_IN);
    else if (s_mode == M_OUT) reasons(SR_PAID_OUT);
    else if (s_mode == M_COUNT && s_view.needs_reason) reasons(SR_DIFFERENCE);
    lv_obj_t *bar = row(s_panel, 448, 54);
    lv_obj_align(bar, LV_ALIGN_BOTTOM_LEFT, 0, 0);
    btn(bar, T(S_BTN_CANCEL), mode_cb, M_SUMMARY, false);
    int cmd = s_mode == M_FLOAT ? SA_OPEN : s_mode == M_COUNT ? SA_CLOSE : SA_ENTRY;
    btn(bar, s_mode == M_FLOAT ? T(S_BTN_OPEN_TILL) : s_mode == M_COUNT ? T(S_BTN_COUNT_CLOSE) : T(S_BTN_RECORD), cmd_cb, cmd, true);
    title_show();
}

static void summary(void) {
    const session_t *v = &s_view;
    char a[40], b[40], c[40], text[320] = "", line[160], words[96];
    const char *cur = v->till.currency;
    switch (v->state) {
        case SS_LOADING: snprintf(text, sizeof text, "%s", T(S_SS_LOADING)); break;
        case SS_CLOSED: snprintf(text, sizeof text, "%s", T(S_SS_CLOSED)); break;
        case SS_OPEN:
            money(a, sizeof a, v->till.float_minor, cur);
            snprintf(text, sizeof text, T(S_SS_OPEN), a);
            if (v->has_expected) { money(b, sizeof b, v->expected_minor, cur); snprintf(line, sizeof line, T(S_SS_EXPECTED), b); }
            else snprintf(line, sizeof line, "%s", v->till.blind ? T(S_SS_BLIND) : "");
            if (line[0]) { strncat(text, "\n", sizeof text - strlen(text) - 1); strncat(text, line, sizeof text - strlen(text) - 1); }
            break;
        case SS_PENDING_OPEN: case SS_PENDING_ENTRY: case SS_PENDING_CLOSE: snprintf(text, sizeof text, "%s", T(S_SS_SENDING)); break;
        case SS_CLOSED_CONFIRMED:
            money(a, sizeof a, v->closed_expected_minor, cur);
            money(b, sizeof b, v->counted_minor, cur);
            money(c, sizeof c, v->difference_minor, cur);
            snprintf(text, sizeof text, T(S_SS_CLOSED_RESULT), a, b, c);
            break;
        case SS_UNCERTAIN: snprintf(text, sizeof text, "%s", T(S_SS_UNKNOWN)); break;
        default: break;
    }
    if (v->has_day && (v->state == SS_CLOSED || v->state == SS_CLOSED_CONFIRMED)) {
        money(a, sizeof a, v->day_sales_minor, cur);
        money(b, sizeof b, v->day_differences_minor, cur);
        snprintf(line, sizeof line, T(S_SS_DAY), v->day_number, a, b);
        strncat(text, "\n", sizeof text - strlen(text) - 1);
        strncat(text, line, sizeof text - strlen(text) - 1);
    }
    if (v->refusal[0]) {   // what was not done, in words
        if (text[0]) strncat(text, "\n", sizeof text - strlen(text) - 1);
        strncat(text, refusal_text(v->refusal, words, sizeof words), sizeof text - strlen(text) - 1);
    }
    lv_obj_t *l = lv_label_create(s_panel);
    lv_label_set_long_mode(l, LV_LABEL_LONG_WRAP);
    lv_obj_set_width(l, 440);
    lv_obj_set_style_text_font(l, &till_font_16, 0);
    lv_obj_align(l, LV_ALIGN_TOP_LEFT, 0, 0);
    lv_label_set_text(l, text);
    lv_obj_t *bar = row(s_panel, 448, 108);
    lv_obj_align(bar, LV_ALIGN_BOTTOM_LEFT, 0, 0);
    switch (v->state) {
        case SS_CLOSED:
            btn(bar, T(S_BTN_OPEN_TILL), mode_cb, M_FLOAT, true);
            btn(bar, T(S_BTN_CLOSE_DAY), cmd_cb, SA_DAY, false);
            break;
        case SS_OPEN:
            btn(bar, T(S_BTN_CASH_IN), mode_cb, M_IN, false);
            btn(bar, T(S_BTN_CASH_OUT), mode_cb, M_OUT, false);
            btn(bar, T(S_BTN_COUNT_CLOSE), mode_cb, M_COUNT, true);
            break;
        case SS_CLOSED_CONFIRMED:
            btn(bar, T(S_BTN_CLOSE_DAY), cmd_cb, SA_DAY, true);
            btn(bar, T(S_BTN_OK), cmd_cb, SC_ACK, false);
            break;
        case SS_REFUSED: btn(bar, T(S_BTN_OK), cmd_cb, SC_ACK, true); break;
        case SS_UNCERTAIN: btn(bar, T(S_BTN_RETRY), cmd_cb, SC_RETRY, true); break;
        default: break;
    }
    if (v->state == SS_OPEN && !v->has_expected && !v->till.blind) {   // asked for: the server tells it, not counted blind
        lv_obj_t *e = btn(s_panel, T(S_BTN_EXPECTED), cmd_cb, SC_EXPECTED, false);
        lv_obj_align(e, LV_ALIGN_TOP_RIGHT, 0, 0);
    }
    bool pending = v->state == SS_PENDING_OPEN || v->state == SS_PENDING_ENTRY || v->state == SS_PENDING_CLOSE;
    if (!pending) btn(bar, T(S_BTN_CLOSE), close_cb, 0, false);
}

static void draw(void) {
    if (s_panel && !lv_obj_is_valid(s_panel)) s_panel = NULL;   // a screen built again took it with it
    if (s_panel) lv_obj_clean(s_panel);
    else {
        s_panel = lv_obj_create(lv_scr_act());
        lv_obj_set_size(s_panel, 472, 312);
        lv_obj_center(s_panel);
        lv_obj_clear_flag(s_panel, LV_OBJ_FLAG_SCROLLABLE);
    }
    s_title = s_reasons = NULL;
    memset(s_count_labels, 0, sizeof s_count_labels);
    lv_obj_move_foreground(s_panel);
    if (s_mode == M_SUMMARY) summary(); else form();
    s_drawn = signature(&s_view);
}

// What the panel shows, as one number: the state, the form and what its text is made of.
static uint32_t signature(const session_t *v) {
    char k[384];
    snprintf(k, sizeof k, "%d|%d|%d|%d|%d|%lld|%d|%s|%s|%d|%s|%lld|%lld|%d|%d|%d", v->state, s_mode, v->has_expected, v->needs_reason,
             v->has_day, (long long)v->expected_minor, v->till.open, v->refusal, v->day_number, v->till.n_den, v->till.currency,
             (long long)v->difference_minor, (long long)v->till.float_minor, v->till.blind, v->till.by_den, v->till.n_reasons);
    uint32_t h = 2166136261u;
    for (const char *p = k; *p; p++) { h ^= (uint8_t)*p; h *= 16777619u; }
    return h | 1;
}

void session_ui_refresh(const shared_t *cp, const ui_port_t *port) {
    s_p = port;
    if (!cp->sess_on) { close_panel(); return; }
    s_view = cp->sess;
    if (s_view.state != s_dismissed) s_dismissed = -1;
    if (s_mode != M_SUMMARY && s_view.state != s_form_state) s_mode = M_SUMMARY;   // the session moved under the form
    if (s_view.needs_reason && s_mode == M_SUMMARY && s_view.state == SS_OPEN) {   // counted again, with its reason
        s_mode = M_COUNT;
        s_form_state = SS_OPEN;
    }
    bool by_itself = s_view.state != SS_OPEN && s_view.state != SS_LOADING && s_dismissed < 0;
    if (!s_by_hand && !by_itself && s_mode == M_SUMMARY) { close_panel(); return; }
    uint32_t sig = signature(&s_view);
    if (s_panel && lv_obj_is_valid(s_panel) && sig == s_drawn) return;   // the person's typing stays as it is
    s_drawn = sig;
    draw();
}

void session_ui_show(void) {
    s_by_hand = true;
    s_dismissed = -1;
    s_mode = M_SUMMARY;
    s_drawn = 0;
    draw();
}
