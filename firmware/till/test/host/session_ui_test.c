// SPDX-License-Identifier: AGPL-3.0-or-later
// #4457 (E06) terminal_session_ui -- the till drawer's panel (main/session_ui.c) over the till's screen on a 480 x 320
// display in memory, driven by a pointer that presses the real buttons, found by their text in each of the five languages:
//   a closed till opens the panel by itself; the float typed and sent as one open; while it is on its way nothing is
//   offered; a cash out takes its reason; the count by denomination adds the till's own notes and coins; a count that
//   differs asks for its reason; the close's figures and the day close; an unknown answer offers Ask again; a refusal is
//   said in words and acknowledged; an open till hides the panel until it is opened from the settings.
#include <stdio.h>
#include <string.h>
#include "cfg.h"
#include "lvgl.h"
#include "strings.h"
#include "ui.h"

cfg_t g_cfg = {.role = "till"};
static int failed, passed;
static const char *s_lang = "en";
#define CHECK(cond, what) do { if (cond) passed++; else { failed++; printf("FAIL [%s] %s\n", s_lang, what); } } while (0)

// ---- the recorder behind the port ----
static session_form_t got;
static int forms;
static void rec_session(const session_form_t *f) { got = *f; forms++; }
static void rec_send(int kind, int index, int64_t value) {}
static bool rec_reset(char *why, int cap) { return false; }
static bool rec_raw(int *rx, int *ry) { return false; }
static void rec_save_cal(const touch_cal_t *c) {}
static void rec_layout(board_layout_t *out) { memset(out, 0, sizeof *out); }
static void forget(void) { memset(&got, 0, sizeof got); forms = 0; }

// ---- a display in memory and a pointer ----
static lv_disp_draw_buf_t draw;
static lv_color_t buf[480 * 40];
static lv_disp_drv_t disp;
static lv_indev_drv_t indev;
static int px, py, pressed;
static void flush(lv_disp_drv_t *d, const lv_area_t *a, lv_color_t *c) { (void)a; (void)c; lv_disp_flush_ready(d); }
static void read(lv_indev_drv_t *d, lv_indev_data_t *data) { (void)d; data->point.x = px; data->point.y = py; data->state = pressed ? LV_INDEV_STATE_PR : LV_INDEV_STATE_REL; }
static void pump(int ms) { for (int t = 0; t < ms; t += 5) { lv_tick_inc(5); lv_timer_handler(); } }

// The first VISIBLE label whose text is [text] ([part]: holds it).
static lv_obj_t *find_in(lv_obj_t *o, const char *text, bool part) {
    if (lv_obj_has_flag(o, LV_OBJ_FLAG_HIDDEN)) return NULL;
    if (lv_obj_check_type(o, &lv_label_class) && (part ? strstr(lv_label_get_text(o), text) != NULL : !strcmp(lv_label_get_text(o), text))) return o;
    for (uint32_t i = 0; i < lv_obj_get_child_cnt(o); i++) {
        lv_obj_t *f = find_in(lv_obj_get_child(o, i), text, part);
        if (f) return f;
    }
    return NULL;
}
static lv_obj_t *find(const char *text) { return find_in(lv_scr_act(), text, false); }
static bool shows(const char *text) { return find_in(lv_scr_act(), text, true) != NULL; }
// The text of [fmt] up to its first conversion: what a formatted line starts with in this language.
static const char *head(const char *fmt) {
    static char h[96];
    snprintf(h, sizeof h, "%s", fmt);
    char *p = strchr(h, '%');
    if (p) *p = 0;
    return h;
}
// Presses the button that carries [text], as a finger would; false when it is not on screen, or not on top.
static bool press_obj(lv_obj_t *l) {
    if (!l) return false;
    lv_obj_t *b = lv_obj_get_parent(l);
    lv_area_t a;
    lv_obj_get_coords(b, &a);
    px = (a.x1 + a.x2) / 2; py = (a.y1 + a.y2) / 2;
    if (px < 0 || px >= 480 || py < 0 || py >= 320) return false;   // off the glass: no finger reaches it
    pressed = 1; pump(60);
    pressed = 0; pump(60);
    return true;
}
static bool press(const char *text) { return press_obj(find(text)); }

static const char *SES = "7e7e7e7e-7e7e-4e7e-8e7e-7e7e7e7e7e7e";

static shared_t till(int state, bool blind, bool by_den) {
    shared_t s;
    memset(&s, 0, sizeof s);
    s.sess_on = true;
    session_t *v = &s.sess;
    v->state = (uint8_t)state;
    v->till.blind = blind;
    v->till.by_den = by_den;
    snprintf(v->till.currency, sizeof v->till.currency, "EUR");
    snprintf(v->till.business_date, sizeof v->till.business_date, "2026-12-18");
    int64_t den[] = {5000, 2000, 1000, 500, 200, 100};
    v->till.n_den = 6;
    memcpy(v->till.den, den, sizeof den);
    const char *codes[] = {"change", "expense", "counting_error", "float_top_up"};
    const uint8_t uses[] = {SR_PAID_IN | SR_PAID_OUT, SR_PAID_OUT, SR_DIFFERENCE, SR_PAID_IN};
    v->till.n_reasons = 4;
    for (int i = 0; i < 4; i++) {
        snprintf(v->till.reasons[i].code, sizeof v->till.reasons[i].code, "%s", codes[i]);
        v->till.reasons[i].uses = uses[i];
    }
    snprintf(v->till.reasons[3].name, sizeof v->till.reasons[3].name, "Float top-up");
    if (state != SS_CLOSED && state != SS_LOADING) {
        v->till.open = state != SS_CLOSED_CONFIRMED;
        snprintf(v->till.session_id, sizeof v->till.session_id, "%s", SES);
        v->till.float_minor = 5000;
    }
    return s;
}
static void show(shared_t *s) { ui_refresh(s); pump(50); }

static void one_language(const char *lang) {
    s_lang = lang;
    strings_set_lang(lang);
    lv_obj_clean(lv_scr_act());
    ui_build_till();
    pump(20);

    // a closed till: the panel opens by itself and offers the float
    shared_t s = till(SS_CLOSED, true, false);
    show(&s);
    CHECK(shows(T(S_SS_CLOSED)), "a closed till says so by itself");
    forget();
    CHECK(press(T(S_BTN_OPEN_TILL)), "Open the till is offered");
    CHECK(shows(head(T(S_SS_FLOAT))), "the float is typed");
    press("5"); press("0"); press("00");
    CHECK(shows("50.00 EUR"), "50.00 typed shows as such");
    CHECK(press(T(S_BTN_OPEN_TILL)) && forms == 1 && got.cmd == SA_OPEN && got.amount_minor == 5000 && got.n_den == 0,
          "the float goes as one open of 5000");
    s = till(SS_PENDING_OPEN, true, false);
    show(&s);
    CHECK(shows(T(S_SS_SENDING)) && !find(T(S_BTN_CLOSE)) && !find(T(S_BTN_OPEN_TILL)), "on its way: nothing else is offered");

    // open and counted blind: the panel goes away by itself; opened from the settings it offers the cash actions
    s = till(SS_OPEN, true, false);
    show(&s);
    CHECK(!find(T(S_BTN_CASH_IN)), "an open till sells: no panel over the keys");
    ui_session_open();
    pump(20);
    show(&s);
    CHECK(shows(T(S_SS_BLIND)) && !find(T(S_BTN_EXPECTED)), "counted blind: no expected cash, and no button to ask for it");
    forget();
    CHECK(press(T(S_BTN_CASH_OUT)), "Cash out is offered");
    CHECK(!find(T(S_RSN_COUNTING_ERROR)) && !find("Float top-up") && find(T(S_RSN_EXPENSE)), "a cash out offers the reasons of cash out only");
    press(T(S_RSN_EXPENSE)); press("3"); press("00");
    CHECK(press(T(S_BTN_RECORD)) && forms == 1 && got.cmd == SA_ENTRY && !strcmp(got.kind, "paid_out") && got.amount_minor == 300
          && !strcmp(got.reason, "expense"), "a cash out of 300 for an expense");
    forget();
    show(&s);
    press(T(S_BTN_CASH_IN));
    CHECK(find("Float top-up") != NULL, "a reason of the business shows its own name");
    CHECK(press(T(S_BTN_CANCEL)) && forms == 0 && find(T(S_BTN_CASH_IN)), "Cancel sends nothing and shows the summary again");

    // not counted blind: the expected cash is asked for and shown
    s = till(SS_OPEN, false, false);
    show(&s);
    forget();
    CHECK(press(T(S_BTN_EXPECTED)) && got.cmd == SC_EXPECTED, "the expected cash is asked for");
    s.sess.has_expected = true;
    s.sess.expected_minor = 5700;
    show(&s);
    CHECK(shows("57.00 EUR"), "and shown");

    // the count by denomination: the till's own notes and coins
    s = till(SS_OPEN, true, true);
    show(&s);
    CHECK(press(T(S_BTN_COUNT_CLOSE)), "Count and close is offered");
    CHECK(shows("50.00  x 0") && shows("1.00  x 0"), "each note and coin of the till, counted from zero");
    lv_obj_t *row = lv_obj_get_parent(find_in(lv_scr_act(), "20.00  x 0", false));
    forget();
    CHECK(press_obj(lv_obj_get_child(lv_obj_get_child(row, 2), 0)) && press_obj(lv_obj_get_child(lv_obj_get_child(row, 2), 0)),
          "two notes of 20 counted");
    CHECK(shows("20.00  x 2") && shows("40.00 EUR"), "the row and the total follow");
    CHECK(press(T(S_BTN_COUNT_CLOSE)) && got.cmd == SA_CLOSE && got.amount_minor == 4000 && got.n_den == 1 && got.den[0].value == 2000
          && got.den[0].count == 2, "the count goes as a close of 4000 by its denominations");

    // a count that differs: counted again with its reason
    s = till(SS_OPEN, true, false);
    s.sess.needs_reason = true;
    snprintf(s.sess.refusal, sizeof s.sess.refusal, "DKL13 difference_reason");
    show(&s);
    CHECK(shows(T(S_SS_NEED_REASON)) && find(T(S_RSN_COUNTING_ERROR)) && !find(T(S_RSN_EXPENSE)), "the reasons of a count's difference are offered");
    forget();
    press(T(S_RSN_COUNTING_ERROR)); press("5"); press("6"); press("00");
    CHECK(press(T(S_BTN_COUNT_CLOSE)) && got.cmd == SA_CLOSE && got.amount_minor == 5600 && !strcmp(got.reason, "counting_error"),
          "the close goes again with its reason");

    // closed: the figures, then the day
    s = till(SS_CLOSED_CONFIRMED, true, false);
    s.sess.closed_expected_minor = 5700; s.sess.counted_minor = 5600; s.sess.difference_minor = -100;
    show(&s);
    CHECK(shows(head(T(S_SS_CLOSED_RESULT))) && shows("-1.00 EUR"), "the close's expected, counted and difference");
    forget();
    CHECK(press(T(S_BTN_CLOSE_DAY)) && got.cmd == SA_DAY, "the day is closed from there");
    s = till(SS_CLOSED, true, false);
    s.sess.has_day = true;
    snprintf(s.sess.day_number, sizeof s.sess.day_number, "Z-7");
    s.sess.day_sales_minor = 12000;
    show(&s);
    CHECK(shows("Z-7") && shows("120.00 EUR"), "the day's number and its sales");

    // an unknown answer, and a refusal
    s = till(SS_UNCERTAIN, true, false);
    show(&s);
    forget();
    CHECK(shows(T(S_SS_UNKNOWN)) && press(T(S_BTN_RETRY)) && got.cmd == SC_RETRY, "an unknown answer offers Ask again");
    CHECK(!find(T(S_BTN_CASH_IN)), "and nothing else meanwhile");
    s = till(SS_REFUSED, true, false);
    snprintf(s.sess.refusal, sizeof s.sess.refusal, "DKL13 above_limit");
    show(&s);
    forget();
    CHECK(shows("DKL13 above_limit") && press(T(S_BTN_OK)) && got.cmd == SC_ACK, "a refusal in words, acknowledged");
    s = till(SS_OPEN, true, false);
    snprintf(s.sess.refusal, sizeof s.sess.refusal, "payment");
    ui_session_open();
    show(&s);
    CHECK(shows(T(S_SS_PAYMENT_FIRST)), "a close under a kept payment says it is settled first");
    CHECK(press(T(S_BTN_CLOSE)) && !find(T(S_BTN_CASH_IN)), "Close puts the panel away");
    s = till(SS_CLOSED, true, false);
    show(&s);
    CHECK(press(T(S_BTN_CLOSE)), "a closed till's panel can be put away");
    show(&s);
    CHECK(!find(T(S_BTN_OPEN_TILL)), "and stays away while nothing changes");
    s.sess.state = SS_UNCERTAIN;
    show(&s);
    CHECK(find(T(S_BTN_RETRY)) != NULL, "until the session moves");

    // a board that reads no session shows no panel at all
    s = till(SS_CLOSED, true, false);
    s.sess_on = false;
    show(&s);
    CHECK(!find(T(S_BTN_OPEN_TILL)), "no session read: no panel");
}

int main(void) {
    lv_init();
    lv_disp_draw_buf_init(&draw, buf, NULL, 480 * 40);
    lv_disp_drv_init(&disp);
    disp.hor_res = 480; disp.ver_res = 320; disp.flush_cb = flush; disp.draw_buf = &draw;
    lv_disp_drv_register(&disp);
    lv_indev_drv_init(&indev);
    indev.type = LV_INDEV_TYPE_POINTER; indev.read_cb = read;
    lv_indev_drv_register(&indev);
    static const ui_port_t port = {.send = rec_send, .factory_reset = rec_reset, .raw_touch = rec_raw, .save_cal = rec_save_cal,
                                   .layout = rec_layout, .session = rec_session};
    ui_init(&port);
    const char *langs[] = {"en", "de", "fr", "es", "it"};
    for (int i = 0; i < 5; i++) one_language(langs[i]);
    printf("session ui: %d passed, %d failed\n", passed, failed);
    return failed ? 1 : 0;
}
