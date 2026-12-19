// SPDX-License-Identifier: AGPL-3.0-or-later
// #4453/#4456 -- the screens: the till (keys, basket, Pay cash, the cash count, Ask again), the receipt roll, the settings and
// the trace box. LVGL only: what a tap means goes out through the port, what is shown comes in as a copy of the state, so
// the host tests drive these very screens with a pointer on the Mac.
#include "ui.h"
#include "enroll.h"
#include "readable_code.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "cfg.h"
#include "device.h"
#include "money_text.h"
#include "session_ui.h"
#include "strings.h"
#include "trace.h"

LV_FONT_DECLARE(till_font_14)
LV_FONT_DECLARE(till_font_16)
LV_FONT_DECLARE(till_font_20)
LV_FONT_DECLARE(till_font_28)

static ui_port_t s_port;

static lv_obj_t *s_status, *s_total, *s_roll_list, *s_basket_label;
// #4675 -- a large glass (the 10.1 in 1024 x 600) shows the basket's lines beside the keys; a small one only its total
static lv_obj_t *s_till_lines;
#define LARGE_GLASS_W 800   // the width from which the basket's lines stand beside the keys
static bool large_glass(void) { return lv_disp_get_hor_res(NULL) >= LARGE_GLASS_W; }
// the width the keys take on a large glass: the rest is the basket's
static int keys_width(void) { return lv_disp_get_hor_res(NULL) * 58 / 100; }
#define FIXED_KEYS 8   // the fixed screen's product keys; a published layout may sell more (#4589)
static lv_obj_t *s_keys[FIXED_KEYS];
static lv_obj_t *s_pay, *s_retry, *s_next, *s_cash, *s_cash_text, *s_cash_ok;
static lv_obj_t *s_lay_tabs, *s_lay_area;   // #4589
static board_layout_t s_lay;
static uint32_t s_lay_rev = UINT32_MAX;
static int s_page;
static const shared_t *s_last;   // the state last shown: the caller's static copy
static lv_obj_t *s_lay_pay, *s_lay_basket, *s_lay_total;   // the cells the state moves, on the page shown
static int64_t s_typed;   // the cash typed on the keypad, in minor units
static int64_t s_cash_due;
static char s_cash_cur[4];
static lv_obj_t *s_settings;

// ---- the quantity keypad: switched with the product keys; the quantity typed goes with the next product tapped ----
static lv_obj_t *s_keypad, *s_keypad_label, *s_switch_label;
static int s_products;   // the keys in use, shown again when the keypad goes away
static bool s_keypad_on;
static int s_qty;   // 0: none typed, the product is added once

static void qty_show(void) {
    char t[64];
    snprintf(t, sizeof t, T(S_ST_QTY), s_qty > 0 ? s_qty : 1);
    if (s_keypad_label) lv_label_set_text(s_keypad_label, t);
    if (s_switch_label) {
        char sw[16];
        if (s_keypad_on) snprintf(sw, sizeof sw, "%s", T(S_BTN_ITEMS));
        else if (s_qty > 0) snprintf(sw, sizeof sw, "x%d", s_qty);
        else snprintf(sw, sizeof sw, "%s", T(S_BTN_KEYPAD));
        lv_label_set_text(s_switch_label, sw);
    }
}
static void keys_visible(bool show);
static bool s_lay_on;   // #4589: the published layout is drawn instead of the fixed keys
static void switch_cb(lv_event_t *e) {
    s_keypad_on = !s_keypad_on;
    if (s_keypad_on) { lv_obj_clear_flag(s_keypad, LV_OBJ_FLAG_HIDDEN); lv_obj_move_foreground(s_keypad); } else lv_obj_add_flag(s_keypad, LV_OBJ_FLAG_HIDDEN);
    keys_visible(!s_keypad_on);
    qty_show();
}
static void qty_key_cb(lv_event_t *e) {
    int d = (int)(intptr_t)lv_event_get_user_data(e);
    if (d < 0) s_qty = 0;                          // C
    else if (s_qty < 999) s_qty = s_qty * 10 + d;  // at most three digits
    qty_show();
}
static void keys_visible(bool show) {
    for (int i = 0; i < FIXED_KEYS; i++) {
        if (show && !s_lay_on && i < s_products) lv_obj_clear_flag(s_keys[i], LV_OBJ_FLAG_HIDDEN); else lv_obj_add_flag(s_keys[i], LV_OBJ_FLAG_HIDDEN);
    }
}
static void key_cb(lv_event_t *e) {
    s_port.send(CMD_TAP, (int)(intptr_t)lv_event_get_user_data(e), s_qty > 0 ? s_qty : 1);
    s_qty = 0;
    qty_show();
}
static void next_cb(lv_event_t *e) { s_port.send(CMD_NEXT, 0, 0); }

static const char *or_unset(const char *v) { return v[0] ? v : T(S_NOT_SET); }

// ---- #4519: the link overlay: the board connects itself by the owner's code, waits for the approval and for a cashier ----
static lv_obj_t *s_link_box, *s_link_text, *s_code_label, *s_code_keys;
static char s_code[ENROLL_CODE_LEN + 1];
static int s_code_n;
enum { CODE_DEL = -1, CODE_OK = -2 };

static void code_show(void) {
    char t[24] = "";
    for (int i = 0, o = 0; i < ENROLL_CODE_LEN; i++) {
        if (i && i % 4 == 0) t[o++] = '-';
        t[o++] = i < s_code_n ? s_code[i] : '_';
        t[o] = 0;
    }
    lv_label_set_text(s_code_label, t);
}
static void code_key_cb(lv_event_t *e) {
    int v = (int)(intptr_t)lv_event_get_user_data(e);
    if (v == CODE_DEL) { if (s_code_n) s_code[--s_code_n] = 0; }
    else if (v == CODE_OK) {
        char n[ENROLL_CODE_LEN + 1];
        if (enroll_code_normal(s_code, n)) { s_port.send(CMD_CODE, 0, enroll_code_pack(n)); s_code_n = 0; s_code[0] = 0; }
        else lv_label_set_text(s_link_text, T(S_ST_CODE_BAD));
    } else if (s_code_n < ENROLL_CODE_LEN) { s_code[s_code_n++] = enroll_symbol_char(v); s_code[s_code_n] = 0; }
    code_show();
}
static void link_box_build(void) {
    s_link_box = lv_obj_create(lv_layer_top());
    lv_obj_set_size(s_link_box, LV_PCT(100), LV_PCT(100));
    lv_obj_set_style_pad_all(s_link_box, 4, 0);
    s_link_text = lv_label_create(s_link_box);
    lv_label_set_long_mode(s_link_text, LV_LABEL_LONG_WRAP);
    lv_obj_set_width(s_link_text, LV_PCT(100));
    lv_obj_set_style_text_font(s_link_text, &till_font_16, 0);
    lv_obj_align(s_link_text, LV_ALIGN_TOP_LEFT, 0, 0);
    s_code_label = lv_label_create(s_link_box);
    lv_obj_set_style_text_font(s_code_label, &till_font_20, 0);
    lv_obj_align(s_code_label, LV_ALIGN_TOP_MID, 0, 44);
    s_code_keys = lv_obj_create(s_link_box);
    lv_obj_set_size(s_code_keys, LV_PCT(100), LV_PCT(66));
    lv_obj_align(s_code_keys, LV_ALIGN_BOTTOM_MID, 0, 0);
    lv_obj_set_flex_flow(s_code_keys, LV_FLEX_FLOW_ROW_WRAP);
    lv_obj_set_style_pad_all(s_code_keys, 2, 0);
    lv_obj_set_style_pad_gap(s_code_keys, 3, 0);
    for (int v = -2; v < 32; v++) {
        if (v == -1) continue;
        lv_obj_t *b = lv_btn_create(s_code_keys);
        lv_obj_set_size(b, LV_PCT(10), LV_PCT(22));
        lv_obj_add_event_cb(b, code_key_cb, LV_EVENT_CLICKED, (void *)(intptr_t)v);
        lv_obj_t *l = lv_label_create(b);
        char t[2] = {enroll_symbol_char(v), 0};
        lv_label_set_text(l, v == CODE_OK ? T(S_BTN_CONNECT) : t);
        lv_obj_center(l);
    }
    lv_obj_t *del = lv_btn_create(s_code_keys);
    lv_obj_set_size(del, LV_PCT(10), LV_PCT(22));
    lv_obj_add_event_cb(del, code_key_cb, LV_EVENT_CLICKED, (void *)(intptr_t)CODE_DEL);
    lv_obj_t *dl = lv_label_create(del);
    lv_label_set_text(dl, "<");
    lv_obj_center(dl);
    code_show();
}
// The overlay over the till or the roll while the board does not sell: what it waits for, and the code keys to connect it.
static void link_refresh(const shared_t *c) {
    if (c->link == LINK_SELLING) {   // gone, with what was typed: the till or the roll is the whole screen again
        if (s_link_box) { lv_obj_del(s_link_box); s_link_box = s_link_text = s_code_label = s_code_keys = NULL; }
        s_code_n = 0;
        s_code[0] = 0;
        return;
    }
    if (!s_link_box) link_box_build();
    lv_obj_clear_flag(s_link_box, LV_OBJ_FLAG_HIDDEN);
    lv_label_set_text(s_link_text, c->status);
    if (c->link == LINK_ENROLL) { lv_obj_clear_flag(s_code_keys, LV_OBJ_FLAG_HIDDEN); lv_obj_clear_flag(s_code_label, LV_OBJ_FLAG_HIDDEN); }
    else { lv_obj_add_flag(s_code_keys, LV_OBJ_FLAG_HIDDEN); lv_obj_add_flag(s_code_label, LV_OBJ_FLAG_HIDDEN); }
}

// ---- the trace box: the newest lines on the screen; a tap shows them all and can send them to Deskilo ----
static lv_obj_t *s_trace_box, *s_trace_label, *s_traces;
static void close_traces_cb(lv_event_t *e) { lv_obj_del(s_traces); s_traces = NULL; }
static void send_traces_cb(lv_event_t *e) { s_port.send(CMD_REPORT, 0, 0); close_traces_cb(e); }
static void open_traces_cb(lv_event_t *e) {
    if (s_traces) return;
    static char all[TRACE_LINES * TRACE_WIDTH];
    trace_dump(all, sizeof all);
    s_traces = lv_obj_create(lv_scr_act());
    lv_obj_set_size(s_traces, 472, 312);
    lv_obj_center(s_traces);
    lv_obj_t *list = lv_obj_create(s_traces);
    lv_obj_set_size(list, 448, 236);
    lv_obj_align(list, LV_ALIGN_TOP_LEFT, 0, 0);
    lv_obj_t *t = lv_label_create(list);
    lv_obj_set_width(t, 420);
    lv_label_set_long_mode(t, LV_LABEL_LONG_WRAP);
    lv_obj_set_style_text_font(t, &till_font_14, 0);
    lv_label_set_text(t, all[0] ? all : T(S_NO_TRACE));
    lv_obj_scroll_to_y(list, LV_COORD_MAX, LV_ANIM_OFF);   // the newest at hand
    lv_obj_t *b1 = lv_btn_create(s_traces);
    lv_obj_align(b1, LV_ALIGN_BOTTOM_LEFT, 0, 0);
    lv_obj_add_event_cb(b1, close_traces_cb, LV_EVENT_CLICKED, NULL);
    lv_label_set_text(lv_label_create(b1), T(S_BTN_CLOSE));
    lv_obj_t *b2 = lv_btn_create(s_traces);
    lv_obj_align(b2, LV_ALIGN_BOTTOM_RIGHT, 0, 0);
    lv_obj_add_event_cb(b2, send_traces_cb, LV_EVENT_CLICKED, NULL);
    lv_label_set_text(lv_label_create(b2), T(S_BTN_SEND));
}
static void build_trace_box(int y, int h) {
    s_trace_box = lv_obj_create(lv_scr_act());
    lv_obj_set_size(s_trace_box, 464, h);
    lv_obj_align(s_trace_box, LV_ALIGN_TOP_LEFT, 8, y);
    lv_obj_set_style_bg_color(s_trace_box, lv_color_hex(0x0B0F14), 0);
    lv_obj_set_style_border_color(s_trace_box, lv_color_hex(0x334455), 0);
    lv_obj_set_style_pad_all(s_trace_box, 3, 0);
    lv_obj_clear_flag(s_trace_box, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_add_flag(s_trace_box, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_event_cb(s_trace_box, open_traces_cb, LV_EVENT_CLICKED, NULL);
    s_trace_label = lv_label_create(s_trace_box);
    lv_obj_set_width(s_trace_label, 452);
    lv_label_set_long_mode(s_trace_label, LV_LABEL_LONG_CLIP);
    lv_obj_set_style_text_font(s_trace_label, &till_font_14, 0);
    lv_obj_set_style_text_color(s_trace_label, lv_color_hex(0x8FA3B8), 0);
    lv_label_set_text(s_trace_label, "");
}
static void trace_box_cb(lv_timer_t *t) {
    static uint32_t seen = UINT32_MAX;
    uint32_t v = trace_version();
    if (!s_trace_label || v == seen) return;
    seen = v;
    char tail[3 * TRACE_WIDTH];
    trace_tail(tail, sizeof tail, lv_obj_get_height(s_trace_box) > 52 ? 3 : 2);
    lv_label_set_text(s_trace_label, tail);
}

static void calibrate_cb(lv_event_t *e);

// ---- the pairing code (#4474): the QR the app scans, over everything, on every board ----
static lv_obj_t *s_pairing;
// the QR's text whole: a shorter copy cut the secret's hash of a board whose firmware version is long, and the app
// refused its QR ("No board shows this code")
static char s_pair_payload[PAIRING_PAYLOAD_LEN], s_pair_fp[12], s_pair_readable[READABLE_CODE_LEN];
bool ui_pairing_shown(void) { return s_pairing != NULL; }
static void pairing_close_cb(lv_event_t *e) {
    if (s_pairing) { lv_obj_del(s_pairing); s_pairing = NULL; }
}
void ui_toggle_pairing(const char *payload, const char *fp, const char *readable) {
    if (s_pairing) { pairing_close_cb(NULL); return; }
    if (readable) snprintf(s_pair_readable, sizeof s_pair_readable, "%s", readable);
    if (payload) snprintf(s_pair_payload, sizeof s_pair_payload, "%s", payload);
    if (fp) snprintf(s_pair_fp, sizeof s_pair_fp, "%s", fp);
    lv_coord_t w = lv_disp_get_hor_res(NULL), h = lv_disp_get_ver_res(NULL);
    s_pairing = lv_obj_create(lv_layer_top());
    lv_obj_set_size(s_pairing, w, h);
    lv_obj_set_pos(s_pairing, 0, 0);
    lv_obj_set_style_bg_color(s_pairing, lv_color_white(), 0);
    lv_obj_set_style_radius(s_pairing, 0, 0);
    lv_obj_set_style_pad_all(s_pairing, 0, 0);   // #4508: the glass is the layout's, edge to edge
    lv_obj_set_style_border_width(s_pairing, 0, 0);
    lv_obj_clear_flag(s_pairing, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_add_flag(s_pairing, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_event_cb(s_pairing, pairing_close_cb, LV_EVENT_CLICKED, NULL);
    bool wide = w > h;
    // #4508 -- the QR dark on light with a quiet zone of its own colour around it, and beside (or under) it one column:
    // the readable code first, then the fingerprint and the hint, laid out so nothing overlaps or leaves the screen
    const lv_coord_t quiet = 12;
    lv_coord_t side = (wide ? h : w * 2 / 3) - 2 * quiet - 8;
    lv_obj_t *box = lv_obj_create(s_pairing);   // the quiet zone: white around the code, on every glass
    lv_obj_remove_style_all(box);
    lv_obj_set_style_bg_color(box, lv_color_white(), 0);
    lv_obj_set_style_bg_opa(box, LV_OPA_COVER, 0);
    lv_obj_set_style_pad_all(box, quiet, 0);
    lv_obj_set_size(box, side + 2 * quiet, side + 2 * quiet);
    lv_obj_clear_flag(box, LV_OBJ_FLAG_SCROLLABLE | LV_OBJ_FLAG_CLICKABLE);
    lv_obj_align(box, wide ? LV_ALIGN_LEFT_MID : LV_ALIGN_TOP_MID, wide ? 4 : 0, wide ? 0 : 4);
    lv_obj_t *qr = lv_qrcode_create(box, side, lv_color_black(), lv_color_white());
    lv_qrcode_update(qr, s_pair_payload, strlen(s_pair_payload));
    lv_obj_center(qr);
    lv_obj_t *col = lv_obj_create(s_pairing);
    lv_obj_remove_style_all(col);
    lv_obj_set_size(col, wide ? w - side - 2 * quiet - 20 : w - 16, wide ? h - 8 : h - side - 2 * quiet - 16);
    lv_obj_align_to(col, box, wide ? LV_ALIGN_OUT_RIGHT_MID : LV_ALIGN_OUT_BOTTOM_MID, wide ? 8 : 0, wide ? 0 : 4);
    lv_obj_set_flex_flow(col, LV_FLEX_FLOW_COLUMN);
    lv_obj_set_flex_align(col, LV_FLEX_ALIGN_CENTER, LV_FLEX_ALIGN_START, LV_FLEX_ALIGN_START);
    lv_obj_set_style_pad_row(col, 8, 0);
    lv_obj_clear_flag(col, LV_OBJ_FLAG_SCROLLABLE | LV_OBJ_FLAG_CLICKABLE);
    lv_obj_t *title = lv_label_create(col);
    lv_label_set_text(title, T(S_PAIR_TITLE));
    lv_label_set_long_mode(title, LV_LABEL_LONG_WRAP);
    lv_obj_set_width(title, LV_PCT(100));
    lv_obj_set_style_text_font(title, &till_font_14, 0);
    // #4466: the readable code, as large as its 11 characters fit the column, for whoever types it instead of scanning
    lv_obj_t *code = lv_label_create(col);
    lv_label_set_text(code, s_pair_readable);
    lv_obj_set_style_text_font(code, &till_font_20, 0);
    lv_obj_t *print = lv_label_create(col);
    lv_label_set_text_fmt(print, T(S_PAIR_CODE), s_pair_fp);
    lv_obj_set_style_text_font(print, &till_font_16, 0);
    lv_obj_t *t = lv_label_create(col);
    lv_label_set_text(t, T(S_PAIR_HINT));
    lv_label_set_long_mode(t, LV_LABEL_LONG_WRAP);
    lv_obj_set_width(t, LV_PCT(100));
    lv_obj_set_style_text_font(t, &till_font_14, 0);
    lv_obj_set_style_text_color(t, lv_color_hex(0x444444), 0);
}
static void pairing_cb(lv_event_t *e) {
    if (s_settings) { lv_obj_del(s_settings); s_settings = NULL; }
    ui_toggle_pairing(NULL, NULL, NULL);
}
static void close_settings_cb(lv_event_t *e) { lv_obj_del(s_settings); s_settings = NULL; }
// #4455 terminal_pending_record_guard -- a board with a payment not settled keeps its setup; the panel says why
static void clear_cb(lv_event_t *e) {
    char why[160] = "";
    if (s_port.factory_reset(why, sizeof why) || !s_settings) return;
    lv_obj_t *l = lv_label_create(s_settings);
    lv_label_set_long_mode(l, LV_LABEL_LONG_WRAP);
    lv_obj_set_width(l, 420);
    lv_obj_set_style_text_color(l, lv_color_hex(0xB00020), 0);
    lv_label_set_text(l, why);
    lv_obj_align(l, LV_ALIGN_CENTER, 0, 10);
}
void ui_session_open(void) { session_ui_show(); }
static void drawer_cb(lv_event_t *e) { close_settings_cb(e); ui_session_open(); }
static void open_settings_cb(lv_event_t *e) {
    if (s_settings) return;
    s_settings = lv_obj_create(lv_scr_act());
    lv_obj_set_size(s_settings, 460, 300);
    lv_obj_center(s_settings);
    lv_obj_t *t = lv_label_create(s_settings);
    lv_label_set_text_fmt(t, T(S_SETTINGS),
        or_unset(g_cfg.role), or_unset(g_cfg.nets[0].ssid), or_unset(g_cfg.workspace_name), or_unset(g_cfg.till));
    lv_obj_set_style_text_font(t, &till_font_16, 0);
    lv_obj_align(t, LV_ALIGN_TOP_LEFT, 0, 0);
    lv_obj_t *b1 = lv_btn_create(s_settings);
    lv_obj_align(b1, LV_ALIGN_BOTTOM_LEFT, 0, 0);
    lv_obj_add_event_cb(b1, close_settings_cb, LV_EVENT_CLICKED, NULL);
    lv_label_set_text(lv_label_create(b1), T(S_BTN_CLOSE));
    lv_obj_t *b2 = lv_btn_create(s_settings);
    lv_obj_set_style_bg_color(b2, lv_color_hex(0xB00020), 0);
    lv_obj_align(b2, LV_ALIGN_BOTTOM_RIGHT, 0, 0);
    lv_obj_add_event_cb(b2, clear_cb, LV_EVENT_LONG_PRESSED, NULL);
    lv_obj_t *b3 = lv_btn_create(s_settings);
    lv_obj_align(b3, LV_ALIGN_BOTTOM_MID, 0, 0);
    lv_obj_add_event_cb(b3, calibrate_cb, LV_EVENT_CLICKED, NULL);
    lv_label_set_text(lv_label_create(b3), T(S_BTN_CALIBRATE));
    lv_obj_t *b4 = lv_btn_create(s_settings);
    lv_obj_align(b4, LV_ALIGN_TOP_RIGHT, 0, 0);
    lv_obj_add_event_cb(b4, pairing_cb, LV_EVENT_CLICKED, NULL);
    lv_label_set_text(lv_label_create(b4), T(S_BTN_PAIRING));
    lv_label_set_text(lv_label_create(b2), T(S_BTN_CLEAR));
    if (s_last && s_last->sess_on) {   // #4457 -- the till drawer: its session, cash in and out, the count and the close
        lv_obj_t *b5 = lv_btn_create(s_settings);
        lv_obj_align(b5, LV_ALIGN_TOP_RIGHT, 0, 48);
        lv_obj_add_event_cb(b5, drawer_cb, LV_EVENT_CLICKED, NULL);
        lv_label_set_text(lv_label_create(b5), T(S_BTN_DRAWER));
    }
}

static void update_cb(lv_event_t *e) { s_port.send(CMD_REFRESH, 0, 0); }

// ---- the touch calibration: four crosses near the corners and one at the centre, the raw reading of each, a mapping
// from them (touch_cal.c refuses one the crosses do not agree with) ----
static int CAL_X[TOUCH_CAL_POINTS], CAL_Y[TOUCH_CAL_POINTS];
static lv_obj_t *s_cal, *s_cal_cross, *s_cal_text;
static lv_timer_t *s_cal_timer;
static int s_cal_step, s_cal_n, s_cal_rx[TOUCH_CAL_POINTS], s_cal_ry[TOUCH_CAL_POINTS];
static long s_cal_sx, s_cal_sy;
static bool s_cal_down;

static void cal_show(void) {
    lv_obj_set_pos(s_cal_cross, CAL_X[s_cal_step] - 20, CAL_Y[s_cal_step] - 20);
    char t[96];
    snprintf(t, sizeof t, T(S_CAL_HINT), s_cal_step + 1);
    lv_label_set_text(s_cal_text, t);
}

static void cal_finish(void) {
    touch_cal_t c;
    if (!touch_cal_fit(lv_disp_get_hor_res(NULL), lv_disp_get_ver_res(NULL), s_cal_rx, s_cal_ry, &c)) {   // a cross the mapping does not put back: nothing is kept
        s_cal_step = 0;
        lv_label_set_text(s_cal_text, T(S_CAL_RETRY));
        lv_obj_set_pos(s_cal_cross, CAL_X[0] - 20, CAL_Y[0] - 20);
        return;
    }
    s_port.save_cal(&c);
    lv_timer_del(s_cal_timer);
    s_cal_timer = NULL;
    lv_obj_del(s_cal);
    s_cal = NULL;
    trace("touch calibrated: swap %ld, x %ld..%ld, y %ld..%ld", (long)c.swap, (long)c.rx0, (long)c.rx1, (long)c.ry0, (long)c.ry1);
}

// Polls the raw touch: a press is averaged, its release takes the cross's reading and moves to the next one.
static void cal_poll(lv_timer_t *t) {
    int rx, ry;
    if (s_port.raw_touch && s_port.raw_touch(&rx, &ry)) {
        s_cal_down = true;
        s_cal_sx += rx; s_cal_sy += ry; s_cal_n++;
        return;
    }
    if (!s_cal_down) return;
    s_cal_down = false;
    if (s_cal_n > 0) {
        s_cal_rx[s_cal_step] = (int)(s_cal_sx / s_cal_n);
        s_cal_ry[s_cal_step] = (int)(s_cal_sy / s_cal_n);
        s_cal_step++;
    }
    s_cal_sx = s_cal_sy = 0; s_cal_n = 0;
    if (s_cal_step == TOUCH_CAL_POINTS) cal_finish(); else cal_show();
}

void ui_calibrate(void) {
    if (s_cal) return;
    touch_cal_targets(lv_disp_get_hor_res(NULL), lv_disp_get_ver_res(NULL), CAL_X, CAL_Y);
    s_cal = lv_obj_create(lv_layer_top());
    lv_obj_set_size(s_cal, lv_disp_get_hor_res(NULL), lv_disp_get_ver_res(NULL));
    lv_obj_set_pos(s_cal, 0, 0);
    lv_obj_set_style_bg_color(s_cal, lv_color_white(), 0);
    lv_obj_set_style_radius(s_cal, 0, 0);
    lv_obj_clear_flag(s_cal, LV_OBJ_FLAG_SCROLLABLE);
    s_cal_text = lv_label_create(s_cal);
    lv_obj_set_style_text_font(s_cal_text, &till_font_16, 0);
    lv_obj_align(s_cal_text, LV_ALIGN_CENTER, 0, 0);
    s_cal_cross = lv_label_create(s_cal);
    lv_obj_set_style_text_font(s_cal_cross, &till_font_28, 0);
    lv_obj_set_style_text_color(s_cal_cross, lv_color_hex(0xB00020), 0);
    lv_label_set_text(s_cal_cross, LV_SYMBOL_PLUS);
    s_cal_step = 0; s_cal_n = 0; s_cal_sx = s_cal_sy = 0; s_cal_down = false;
    cal_show();
    s_cal_timer = lv_timer_create(cal_poll, 20, NULL);
}

static void calibrate_cb(lv_event_t *e) {
    if (s_settings) { lv_obj_del(s_settings); s_settings = NULL; }
    ui_calibrate();
}

static void build_common(const char *title) {
    lv_obj_t *scr = lv_scr_act();
    lv_obj_set_style_bg_color(scr, lv_color_hex(0x101820), 0);
    lv_obj_t *t = lv_label_create(scr);
    lv_obj_set_style_text_color(t, lv_color_white(), 0);
    lv_obj_set_style_text_font(t, &till_font_20, 0);
    lv_label_set_text(t, title);
    lv_obj_align(t, LV_ALIGN_TOP_LEFT, 10, 8);
    if (strcmp(g_cfg.role, "roll") != 0) {   // the customer's roll has no settings; the till's need a long press, a staff gesture
        lv_obj_t *g = lv_btn_create(scr);
        lv_obj_set_size(g, 44, 34);
        lv_obj_align(g, LV_ALIGN_TOP_RIGHT, -8, 4);
        lv_obj_add_event_cb(g, open_settings_cb, LV_EVENT_LONG_PRESSED, NULL);
        lv_label_set_text(lv_label_create(g), LV_SYMBOL_SETTINGS);
        // the products read again without a restart
        lv_obj_t *u = lv_btn_create(scr);
        lv_obj_set_size(u, 44, 34);
        lv_obj_align(u, LV_ALIGN_TOP_RIGHT, -58, 4);
        lv_obj_add_event_cb(u, update_cb, LV_EVENT_CLICKED, NULL);
        lv_label_set_text(lv_label_create(u), LV_SYMBOL_REFRESH);
    }
    s_status = lv_label_create(scr);
    lv_obj_set_style_text_color(s_status, lv_color_hex(0x9fd3ff), 0);
    // two lines between the title and the gear, never cut with dots: a refusal's code and words, and the longer languages,
    // stay readable (the trace box keeps the whole text too)
    lv_obj_set_style_text_font(s_status, &till_font_14, 0);
    lv_label_set_long_mode(s_status, LV_LABEL_LONG_WRAP);
    lv_obj_set_size(s_status, LV_MIN(200, lv_disp_get_hor_res(NULL) - 262), 36);   // #4600: narrower on a turned screen
    lv_obj_align(s_status, LV_ALIGN_TOP_LEFT, 150, 6);
    lv_label_set_text(s_status, "");
}

static void pay_cb(lv_event_t *e) { s_port.send(CMD_PAY, 0, 0); }
static void retry_cb(lv_event_t *e) { s_port.send(CMD_RETRY, 0, 0); }

static void cash_show(void) {
    char due[40], given[40], change[40], t[160];
    money(due, sizeof due, s_cash_due, s_cash_cur);
    money(given, sizeof given, s_typed, s_cash_cur);
    if (s_typed >= s_cash_due) money(change, sizeof change, s_typed - s_cash_due, s_cash_cur); else snprintf(change, sizeof change, "-");
    snprintf(t, sizeof t, T(S_CASH_LINES), due, given, change);
    lv_label_set_text(s_cash_text, t);
    if (s_typed >= s_cash_due) lv_obj_clear_state(s_cash_ok, LV_STATE_DISABLED); else lv_obj_add_state(s_cash_ok, LV_STATE_DISABLED);
}
static void cash_key_cb(lv_event_t *e) {
    const char *k = lv_label_get_text(lv_obj_get_child(lv_event_get_target(e), 0));
    if (!strcmp(k, "C")) s_typed = 0;
    else if (strchr(k, '=')) s_typed = s_cash_due;                // exact amount
    else if (s_typed < 100000000000LL) {                          // at most 12 digits: never an overflow
        for (const char *d = k; *d; d++) s_typed = s_typed * 10 + (*d - '0');
    }
    cash_show();
}
static void cash_done_cb(lv_event_t *e) {
    int ok = (int)(intptr_t)lv_event_get_user_data(e);
    if (ok && s_typed < s_cash_due) return;                       // too little: nothing is sent
    s_port.send(CMD_CASH, ok, s_typed);
}
static void cash_open(int64_t due, const char *cur) {
    if (s_cash) return;
    s_cash_due = due; s_typed = 0;
    snprintf(s_cash_cur, sizeof s_cash_cur, "%s", cur);
    s_cash = lv_obj_create(lv_scr_act());
    lv_obj_set_size(s_cash, 472, 312);
    lv_obj_center(s_cash);
    lv_obj_clear_flag(s_cash, LV_OBJ_FLAG_SCROLLABLE);
    s_cash_text = lv_label_create(s_cash);
    lv_obj_set_style_text_font(s_cash_text, &till_font_20, 0);
    lv_obj_align(s_cash_text, LV_ALIGN_TOP_LEFT, 0, 0);
    static const char *keys[] = {"7", "8", "9", "4", "5", "6", "1", "2", "3", "C", "0", "00"};
    for (int i = 0; i < 12; i++) {   // a 3 x 4 keypad on the right
        lv_obj_t *b = lv_btn_create(s_cash);
        lv_obj_set_size(b, 62, 46);
        lv_obj_align(b, LV_ALIGN_TOP_RIGHT, -(2 - i % 3) * 68, (i / 3) * 52);
        lv_label_set_text(lv_label_create(b), keys[i]);
        lv_obj_add_event_cb(b, cash_key_cb, LV_EVENT_CLICKED, NULL);
    }
    lv_obj_t *exact = lv_btn_create(s_cash);   // "=": the exact amount, under the totals
    lv_obj_set_size(exact, 120, 46);
    lv_obj_align(exact, LV_ALIGN_TOP_LEFT, 0, 112);
    lv_label_set_text(lv_label_create(exact), T(S_BTN_EXACT));
    lv_obj_add_event_cb(exact, cash_key_cb, LV_EVENT_CLICKED, NULL);
    lv_obj_t *cancel = lv_btn_create(s_cash);
    lv_obj_align(cancel, LV_ALIGN_BOTTOM_LEFT, 0, 0);
    lv_label_set_text(lv_label_create(cancel), T(S_BTN_CANCEL));
    lv_obj_add_event_cb(cancel, cash_done_cb, LV_EVENT_CLICKED, (void *)(intptr_t)0);
    s_cash_ok = lv_btn_create(s_cash);
    lv_obj_set_size(s_cash_ok, 200, 46);
    lv_obj_align(s_cash_ok, LV_ALIGN_BOTTOM_LEFT, 110, 0);
    lv_obj_set_style_bg_color(s_cash_ok, lv_color_hex(0x1B7F3B), 0);
    lv_label_set_text(lv_label_create(s_cash_ok), T(S_BTN_CASH_OK));
    lv_obj_add_event_cb(s_cash_ok, cash_done_cb, LV_EVENT_CLICKED, (void *)(intptr_t)1);
    cash_show();
}
static void cash_close(void) { if (s_cash) { lv_obj_del(s_cash); s_cash = NULL; } }

void ui_build_till(void) {
    build_common(T(S_TITLE_TILL));
    s_lay_rev = UINT32_MAX;   // #4589: a new screen draws the layout it is given again
    s_lay_on = false;
    s_page = 0;
    s_lay_pay = s_lay_basket = s_lay_total = NULL;
    lv_obj_t *scr = lv_scr_act();
    // the keys: 112 x 70 on the 480 x 320 glass; on a large one they fill the left of the screen, four to a row
    bool large = large_glass();
    int kw = large ? (keys_width() - 6 * 5) / 4 : 112, kh = large ? 110 : 70;
    for (int i = 0; i < FIXED_KEYS; i++) {
        s_keys[i] = lv_btn_create(scr);
        lv_obj_set_size(s_keys[i], kw, kh);
        lv_obj_align(s_keys[i], LV_ALIGN_TOP_LEFT, 6 + (i % 4) * (kw + 6), 46 + (i / 4) * (kh + 6));
        lv_obj_add_event_cb(s_keys[i], key_cb, LV_EVENT_CLICKED, (void *)(intptr_t)i);
        lv_obj_add_flag(s_keys[i], LV_OBJ_FLAG_HIDDEN);
        lv_obj_t *l = lv_label_create(s_keys[i]);
        lv_label_set_long_mode(l, LV_LABEL_LONG_DOT);
        lv_obj_set_width(l, kw - 12);
        lv_obj_set_style_text_align(l, LV_TEXT_ALIGN_CENTER, 0);
        lv_obj_center(l);
    }
    // the keypad sits where the product keys are; the switch beside the update button shows which one is up
    s_keypad = lv_obj_create(scr);
    lv_obj_set_size(s_keypad, 468, 148);
    lv_obj_align(s_keypad, LV_ALIGN_TOP_LEFT, 6, 46);
    lv_obj_clear_flag(s_keypad, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_set_style_pad_all(s_keypad, 4, 0);
    s_keypad_label = lv_label_create(s_keypad);
    lv_obj_set_style_text_font(s_keypad_label, &till_font_16, 0);
    lv_obj_align(s_keypad_label, LV_ALIGN_TOP_LEFT, 4, 0);
    static const char *digits[] = {"1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "C"};
    for (int i = 0; i < 11; i++) {
        lv_obj_t *b = lv_btn_create(s_keypad);
        lv_obj_set_size(b, 66, 50);
        lv_obj_align(b, LV_ALIGN_TOP_LEFT, (i % 6) * 74, 26 + (i / 6) * 58);
        lv_obj_add_event_cb(b, qty_key_cb, LV_EVENT_CLICKED, (void *)(intptr_t)(i == 10 ? -1 : (i == 9 ? 0 : i + 1)));
        lv_label_set_text(lv_label_create(b), digits[i]);
    }
    lv_obj_add_flag(s_keypad, LV_OBJ_FLAG_HIDDEN);
    lv_obj_t *sw = lv_btn_create(scr);
    lv_obj_set_size(sw, 58, 34);
    lv_obj_align(sw, LV_ALIGN_TOP_RIGHT, -108, 4);
    lv_obj_add_event_cb(sw, switch_cb, LV_EVENT_CLICKED, NULL);
    s_switch_label = lv_label_create(sw);
    lv_obj_center(s_switch_label);
    qty_show();
    if (large) {   // #4675 -- the basket's lines, right of the keys, above the pay row
        int x = keys_width() + 6, W = lv_disp_get_hor_res(NULL), H = lv_disp_get_ver_res(NULL);
        s_till_lines = lv_obj_create(scr);
        lv_obj_set_size(s_till_lines, W - x - 8, H - 46 - 70);
        lv_obj_align(s_till_lines, LV_ALIGN_TOP_LEFT, x, 46);
        lv_obj_set_style_bg_color(s_till_lines, lv_color_hex(0xFAF7EE), 0);
        lv_obj_set_style_text_color(s_till_lines, lv_color_hex(0x202020), 0);
        lv_obj_set_flex_flow(s_till_lines, LV_FLEX_FLOW_COLUMN);
    }
    build_trace_box(large ? 46 + 3 * (kh + 6) : 198, 58);
    s_basket_label = lv_label_create(scr);
    lv_obj_set_style_text_color(s_basket_label, lv_color_white(), 0);
    lv_obj_set_style_text_font(s_basket_label, &till_font_28, 0);
    lv_obj_align(s_basket_label, LV_ALIGN_BOTTOM_LEFT, 12, -14);
    lv_label_set_text(s_basket_label, "");
    lv_obj_t *n = lv_btn_create(scr);
    s_next = n;
    lv_obj_set_size(n, 150, 50);
    lv_obj_align(n, LV_ALIGN_BOTTOM_RIGHT, -8, -8);
    lv_obj_add_event_cb(n, next_cb, LV_EVENT_CLICKED, NULL);
    lv_label_set_text(lv_label_create(n), T(S_ST_NEXT));
    s_pay = lv_btn_create(scr);
    lv_obj_set_size(s_pay, 120, 50);
    lv_obj_align(s_pay, LV_ALIGN_BOTTOM_RIGHT, -166, -8);
    lv_obj_set_style_bg_color(s_pay, lv_color_hex(0x1B7F3B), 0);
    lv_obj_add_event_cb(s_pay, pay_cb, LV_EVENT_CLICKED, NULL);
    lv_label_set_text(lv_label_create(s_pay), T(S_BTN_PAY));
    lv_obj_add_state(s_pay, LV_STATE_DISABLED);
    s_retry = lv_btn_create(scr);
    lv_obj_set_size(s_retry, 120, 50);
    lv_obj_align(s_retry, LV_ALIGN_BOTTOM_RIGHT, -166, -8);
    lv_obj_add_event_cb(s_retry, retry_cb, LV_EVENT_CLICKED, NULL);
    lv_label_set_text(lv_label_create(s_retry), T(S_BTN_RETRY));
    lv_obj_add_flag(s_retry, LV_OBJ_FLAG_HIDDEN);
    // #4589 -- the published layout's place, under the title row; the status line opens the traces while it is drawn
    s_lay_tabs = lv_obj_create(scr);
    s_lay_area = lv_obj_create(scr);
    for (lv_obj_t *o = s_lay_tabs; o; o = o == s_lay_tabs ? s_lay_area : NULL) {
        lv_obj_set_style_bg_opa(o, LV_OPA_TRANSP, 0);
        lv_obj_set_style_border_width(o, 0, 0);
        lv_obj_set_style_pad_all(o, 0, 0);
        lv_obj_clear_flag(o, LV_OBJ_FLAG_SCROLLABLE);
        lv_obj_add_flag(o, LV_OBJ_FLAG_HIDDEN);
    }
    lv_obj_add_flag(s_status, LV_OBJ_FLAG_CLICKABLE);
    lv_obj_add_event_cb(s_status, open_traces_cb, LV_EVENT_CLICKED, NULL);
}

void ui_build_roll(void) {
    build_common(T(S_TITLE_ROLL));
    lv_obj_t *scr = lv_scr_act();
    s_roll_list = lv_obj_create(scr);
    lv_obj_set_size(s_roll_list, 464, 158);
    lv_obj_align(s_roll_list, LV_ALIGN_TOP_LEFT, 8, 46);
    lv_obj_set_style_bg_color(s_roll_list, lv_color_hex(0xFAF7EE), 0);
    lv_obj_set_style_text_color(s_roll_list, lv_color_hex(0x202020), 0);
    lv_obj_set_flex_flow(s_roll_list, LV_FLEX_FLOW_COLUMN);
    build_trace_box(210, 46);
    s_total = lv_label_create(scr);
    lv_obj_set_style_text_color(s_total, lv_color_white(), 0);
    lv_obj_set_style_text_font(s_total, &till_font_28, 0);
    lv_obj_align(s_total, LV_ALIGN_BOTTOM_RIGHT, -12, -12);
    lv_label_set_text(s_total, "");
}

// ---- #4589 the published layout: its pages as tabs, each cell at its place on the page's grid ----

static const char *fn_name(int fn) {
    switch (fn) {
    case BL_FN_PAY_CASH: return T(S_BTN_PAY);
    case BL_FN_PAY_CARD: return T(S_LAY_CARD);
    case BL_FN_NEXT: return T(S_BTN_NEXT);
    case BL_FN_VOID: return T(S_LAY_VOID);
    case BL_FN_DISCOUNT: return T(S_LAY_DISCOUNT);
    case BL_FN_QUANTITY: return T(S_LAY_QUANTITY);
    case BL_FN_PRICE: return T(S_LAY_PRICE);
    case BL_FN_DEPOSIT: return T(S_LAY_DEPOSIT);
    case BL_FN_DRAWER: return T(S_LAY_DRAWER);
    case BL_FN_REPRINT: return T(S_LAY_REPRINT);
    default: return T(S_LAY_UNKNOWN);
    }
}
static const char *kind_name(int kind) {
    switch (kind) {
    case BL_CALCULATOR: return T(S_LAY_CALCULATOR);
    case BL_SCAN: return T(S_LAY_SCAN);
    case BL_CUSTOMER: return T(S_LAY_CUSTOMER);
    case BL_PASSES: return T(S_LAY_PASSES);
    case BL_CASH_NOTES: return T(S_LAY_CASH_NOTES);
    default: return T(S_LAY_UNKNOWN);
    }
}

static lv_obj_t *lay_btn(lv_obj_t *parent, const char *text, lv_event_cb_t cb, intptr_t arg, bool enabled) {
    lv_obj_t *b = lv_btn_create(parent);
    lv_obj_set_style_pad_all(b, 2, 0);
    if (cb) lv_obj_add_event_cb(b, cb, LV_EVENT_CLICKED, (void *)arg);
    if (!enabled) lv_obj_add_state(b, LV_STATE_DISABLED);
    lv_obj_t *l = lv_label_create(b);
    lv_label_set_long_mode(l, LV_LABEL_LONG_WRAP);
    lv_obj_set_style_text_align(l, LV_TEXT_ALIGN_CENTER, 0);
    lv_obj_set_style_text_font(l, &till_font_14, 0);
    lv_label_set_text(l, text);
    return b;
}
static void lay_page(int page);
static void page_cb(lv_event_t *e) { lay_page((int)(intptr_t)lv_event_get_user_data(e)); }
static void quantity_cb(lv_event_t *e) { switch_cb(e); }

// The keypad cell: the quantity digits, as the keypad behind the switch types them.
static void lay_keypad(lv_obj_t *cell, int w, int h) {
    static const char *digits[] = {"1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "C"};
    int bw = (w - 8) / 4, bh = (h - 6) / 3;
    for (int i = 0; i < 11; i++) {
        lv_obj_t *b = lay_btn(cell, digits[i], qty_key_cb, i == 10 ? -1 : (i == 9 ? 0 : i + 1), true);
        lv_obj_set_size(b, bw - 2, bh - 2);
        lv_obj_set_pos(b, (i % 4) * bw, (i / 4) * bh);
    }
}

static void lay_page(int page) {
    if (page < 0 || page >= s_lay.n_pages) return;
    s_page = page;
    lv_obj_clean(s_lay_area);
    s_lay_pay = s_lay_basket = s_lay_total = NULL;
    // the tabs: the page shown is checked
    for (uint32_t i = 0; i < lv_obj_get_child_cnt(s_lay_tabs); i++) {
        lv_obj_t *t = lv_obj_get_child(s_lay_tabs, i);
        if ((int)i == page) lv_obj_add_state(t, LV_STATE_CHECKED); else lv_obj_clear_state(t, LV_STATE_CHECKED);
    }
    const bl_page_t *p = &s_lay.pages[page];
    int W = lv_obj_get_width(s_lay_area), H = lv_obj_get_height(s_lay_area);
    int cw = W / p->cols, rh = H / p->rows;
    for (int k = 0; k < p->n; k++) {
        const bl_cell_t *c = &p->cells[k];
        int w = c->col_span * cw - 4, h = c->row_span * rh - 4;
        lv_obj_t *o;
        char text[96];
        switch (c->kind) {
        case BL_ITEM:
            if (c->arg >= 0 && s_last && c->arg < s_last->n_products) {
                const product_t *pr = &s_last->products[(int)c->arg];
                char a[24];
                money(a, sizeof a, pr->price_minor, "");
                snprintf(text, sizeof text, "%s\n%s", pr->name, a);
                o = lay_btn(s_lay_area, text, key_cb, c->arg, true);
            } else o = lay_btn(s_lay_area, T(S_LAY_GONE), NULL, 0, false);
            break;
        case BL_CATEGORY:
            o = lay_btn(s_lay_area, c->label >= 0 ? s_lay.labels[(int)c->label] : (c->arg >= 0 ? s_lay.pages[(int)c->arg].name : ""),
                        c->arg >= 0 ? page_cb : NULL, c->arg, c->arg >= 0);
            break;
        case BL_FUNCTION:
            if (c->fn == BL_FN_PAY_CASH) {
                o = s_lay_pay = lay_btn(s_lay_area, fn_name(c->fn), pay_cb, 0, false);
                lv_obj_set_style_bg_color(o, lv_color_hex(0x1B7F3B), 0);
            } else if (c->fn == BL_FN_NEXT) o = lay_btn(s_lay_area, fn_name(c->fn), next_cb, 0, true);
            else if (c->fn == BL_FN_QUANTITY) o = lay_btn(s_lay_area, fn_name(c->fn), quantity_cb, 0, true);
            else o = lay_btn(s_lay_area, fn_name(c->fn), NULL, 0, false);
            break;
        case BL_KEYPAD:
            o = lv_obj_create(s_lay_area);
            lv_obj_set_style_pad_all(o, 2, 0);
            lv_obj_clear_flag(o, LV_OBJ_FLAG_SCROLLABLE);
            lay_keypad(o, w, h);
            break;
        case BL_BASKET:
        case BL_TOTAL:
            o = lv_obj_create(s_lay_area);
            lv_obj_set_style_pad_all(o, 3, 0);
            lv_obj_set_style_bg_color(o, lv_color_hex(0x0B0F14), 0);
            lv_obj_set_style_border_color(o, lv_color_hex(0x334455), 0);
            {
                lv_obj_t *l = lv_label_create(o);
                lv_obj_set_width(l, w - 10);
                lv_label_set_long_mode(l, LV_LABEL_LONG_WRAP);
                lv_obj_set_style_text_color(l, lv_color_white(), 0);
                lv_obj_set_style_text_font(l, c->kind == BL_TOTAL ? &till_font_20 : &till_font_14, 0);
                lv_label_set_text(l, "");
                if (c->kind == BL_BASKET) s_lay_basket = l; else s_lay_total = l;
            }
            break;
        default:
            o = lay_btn(s_lay_area, kind_name(c->kind), NULL, 0, false);
        }
        lv_obj_set_size(o, w, h);
        lv_obj_set_pos(o, c->col * cw + 2, c->row * rh + 2);
    }
}

// Draws the layout [rev] holds when it sells, or brings the fixed screen back.
static void lay_apply(const shared_t *c) {
    if (c->layout_rev == s_lay_rev || !s_port.layout) return;
    s_lay_rev = c->layout_rev;
    s_port.layout(&s_lay);
    s_lay_on = s_lay.n_pages > 0 && board_layout_sells(&s_lay);
    lv_obj_clean(s_lay_tabs);
    lv_obj_t *fixed[] = {s_pay, s_next, s_basket_label, s_trace_box, s_till_lines};
    for (size_t i = 0; i < sizeof fixed / sizeof fixed[0]; i++) {
        if (!fixed[i]) continue;
        if (s_lay_on) lv_obj_add_flag(fixed[i], LV_OBJ_FLAG_HIDDEN); else lv_obj_clear_flag(fixed[i], LV_OBJ_FLAG_HIDDEN);
    }
    if (!s_lay_on) {
        lv_obj_add_flag(s_lay_tabs, LV_OBJ_FLAG_HIDDEN);
        lv_obj_add_flag(s_lay_area, LV_OBJ_FLAG_HIDDEN);
        lv_obj_clean(s_lay_area);
        s_lay_pay = s_lay_basket = s_lay_total = NULL;
        keys_visible(!s_keypad_on);
        return;
    }
    keys_visible(false);
    int W = lv_disp_get_hor_res(NULL), H = lv_disp_get_ver_res(NULL), top = 44;
    if (s_lay.n_pages > 1) {
        lv_obj_clear_flag(s_lay_tabs, LV_OBJ_FLAG_HIDDEN);
        lv_obj_set_size(s_lay_tabs, W - 8, 30);
        lv_obj_set_pos(s_lay_tabs, 4, top);
        // each tab as wide as its name needs, the row never wider than the screen (a name too long is cut with dots)
        int want[BL_MAX_PAGES], tw[BL_MAX_PAGES], x = 0;
        for (int i = 0; i < s_lay.n_pages; i++) {
            lv_point_t sz;
            lv_txt_get_size(&sz, s_lay.pages[i].name[0] ? s_lay.pages[i].name : "-", &till_font_14, 0, 0, LV_COORD_MAX,
                            LV_TEXT_FLAG_NONE);
            want[i] = sz.x + 24;
        }
        board_layout_tab_widths(want, s_lay.n_pages, W - 8, 4, tw);
        for (int i = 0; i < s_lay.n_pages; i++) {
            lv_obj_t *t = lay_btn(s_lay_tabs, s_lay.pages[i].name[0] ? s_lay.pages[i].name : "-", page_cb, i, true);
            lv_obj_set_size(t, tw[i], 28);
            lv_obj_set_pos(t, x, 0);
            lv_obj_t *l = lv_obj_get_child(t, 0);
            lv_label_set_long_mode(l, LV_LABEL_LONG_DOT);
            lv_obj_set_width(l, tw[i] - 4);
            x += tw[i] + 4;
        }
        top += 32;
    } else lv_obj_add_flag(s_lay_tabs, LV_OBJ_FLAG_HIDDEN);
    lv_obj_clear_flag(s_lay_area, LV_OBJ_FLAG_HIDDEN);
    lv_obj_set_size(s_lay_area, W - 8, H - top - 4);
    lv_obj_set_pos(s_lay_area, 4, top);
    lv_obj_update_layout(s_lay_area);
    lay_page(s_page < s_lay.n_pages ? s_page : 0);
}

// What the state moves on the page shown: Take cash only on a priced basket, the basket's lines, the total and change.
static void lay_refresh(const shared_t *c, bool payable) {
    if (s_lay_pay) { if (payable) lv_obj_clear_state(s_lay_pay, LV_STATE_DISABLED); else lv_obj_add_state(s_lay_pay, LV_STATE_DISABLED); }
    char m[40];
    if (s_lay_basket) {
        static char text[MAX_LINES * 72 + 80];
        text[0] = 0;
        if (c->has_roll)
            for (int i = 0; i < c->roll.n; i++) {
                char a[24], row[96];
                money(a, sizeof a, c->roll.lines[i].gross_minor, c->roll.currency);
                snprintf(row, sizeof row, "%s x %s  %s\n", c->roll.lines[i].qty, c->roll.lines[i].label, a);
                strncat(text, row, sizeof text - strlen(text) - 1);
            }
        if (c->unconfirmed) {
            money(m, sizeof m, c->shown_total, c->roll.currency);
            char tt[88]; snprintf(tt, sizeof tt, T(S_BASKET), c->shown_items, m);
            strncat(text, tt, sizeof text - strlen(text) - 1);
            strncat(text, " ...", sizeof text - strlen(text) - 1);
        }
        lv_label_set_text(s_lay_basket, text[0] ? text : T(S_LAY_BASKET));
    }
    if (s_lay_total) {
        char tt[120] = "";
        int64_t total = c->unconfirmed ? c->shown_total : (c->has_roll ? c->roll.total_minor : 0);
        money(m, sizeof m, total, c->roll.currency);
        snprintf(tt, sizeof tt, T(S_TOTAL), m);
        if (c->phase == PH_PAID && c->given >= c->due) {
            char ch[40], line[64];
            money(ch, sizeof ch, c->given - c->due, c->roll.currency);
            snprintf(line, sizeof line, T(S_CHANGE), ch);
            strncat(tt, "\n", sizeof tt - strlen(tt) - 1);
            strncat(tt, line, sizeof tt - strlen(tt) - 1);
        }
        lv_label_set_text(s_lay_total, tt);
    }
}

// The basket's lines, one row each: quantity, label and amount (the roll, and the till on a large glass).
static void basket_rows(lv_obj_t *list, const shared_t *cp) {
    lv_obj_clean(list);
    if (!cp->has_roll) return;
    for (int i = 0; i < cp->roll.n; i++) {
        char a[24], row[120];
        money(a, sizeof a, cp->roll.lines[i].gross_minor, cp->roll.currency);
        snprintf(row, sizeof row, "%s x %s   %s", cp->roll.lines[i].qty, cp->roll.lines[i].label, a);
        lv_obj_t *l = lv_label_create(list);
        lv_obj_set_style_text_font(l, &till_font_16, 0);
        lv_label_set_text(l, row);
    }
}

// ---- #4472 the price tag: one item's name and price, large; what went wrong in small under it ----
static lv_obj_t *s_tag_name, *s_tag_price, *s_tag_regular;

void ui_build_tag(void) {
    lv_obj_t *scr = lv_scr_act();
    lv_coord_t w = lv_disp_get_hor_res(NULL);
    lv_obj_set_style_bg_color(scr, lv_color_white(), 0);
    s_tag_name = lv_label_create(scr);
    lv_obj_set_style_text_font(s_tag_name, &till_font_20, 0);
    lv_obj_set_style_text_align(s_tag_name, LV_TEXT_ALIGN_CENTER, 0);
    lv_label_set_long_mode(s_tag_name, LV_LABEL_LONG_WRAP);
    lv_obj_set_width(s_tag_name, w - 16);
    lv_obj_align(s_tag_name, LV_ALIGN_TOP_MID, 0, 24);
    lv_label_set_text(s_tag_name, T(S_TITLE_TAG));
    s_tag_price = lv_label_create(scr);
    lv_obj_set_style_text_font(s_tag_price, &till_font_28, 0);
    lv_obj_set_style_text_align(s_tag_price, LV_TEXT_ALIGN_CENTER, 0);
    lv_obj_set_width(s_tag_price, w - 16);
    lv_obj_align(s_tag_price, LV_ALIGN_CENTER, 0, 20);
    lv_label_set_text(s_tag_price, "");
    // #4681 the regular price above a promotion's, struck through
    s_tag_regular = lv_label_create(scr);
    lv_obj_set_style_text_font(s_tag_regular, &till_font_20, 0);
    lv_obj_set_style_text_align(s_tag_regular, LV_TEXT_ALIGN_CENTER, 0);
    lv_obj_set_style_text_decor(s_tag_regular, LV_TEXT_DECOR_STRIKETHROUGH, 0);
    lv_obj_set_style_text_color(s_tag_regular, lv_color_hex(0x616161), 0);
    lv_obj_set_width(s_tag_regular, w - 16);
    lv_obj_align(s_tag_regular, LV_ALIGN_CENTER, 0, -18);
    lv_label_set_text(s_tag_regular, "");
    s_status = lv_label_create(scr);
    lv_obj_set_style_text_font(s_status, &till_font_14, 0);
    lv_obj_set_style_text_color(s_status, lv_color_hex(0xb00020), 0);
    lv_obj_set_style_text_align(s_status, LV_TEXT_ALIGN_CENTER, 0);
    lv_label_set_long_mode(s_status, LV_LABEL_LONG_WRAP);
    lv_obj_set_width(s_status, w - 16);
    lv_obj_align(s_status, LV_ALIGN_BOTTOM_MID, 0, -8);
    lv_label_set_text(s_status, "");
}

static void tag_refresh(const shared_t *cp) {
    if (!cp->has_tag) {
        lv_label_set_text(s_tag_name, T(S_TITLE_TAG)); lv_label_set_text(s_tag_price, ""); lv_label_set_text(s_tag_regular, "");
        return;
    }
    char m[40], r[40] = "";
    money(m, sizeof m, cp->tag.price_minor, cp->tag.currency);
    if (cp->tag.regular_minor > cp->tag.price_minor) money(r, sizeof r, cp->tag.regular_minor, cp->tag.currency);
    lv_label_set_text(s_tag_name, cp->tag.name);
    lv_label_set_text(s_tag_price, m);
    lv_label_set_text(s_tag_regular, r);
}

// ---- #4473 the seat display: the place's name, Free or Taken with its time, the next booking, and its space code ----
static lv_obj_t *s_seat_name, *s_seat_state, *s_seat_range, *s_seat_next, *s_seat_qr, *s_seat_scan;
static char s_seat_code[128];

static lv_obj_t *seat_label(lv_obj_t *scr, const lv_font_t *font, lv_coord_t y) {
    lv_obj_t *l = lv_label_create(scr);
    lv_obj_set_style_text_font(l, font, 0);
    lv_obj_set_style_text_align(l, LV_TEXT_ALIGN_CENTER, 0);
    lv_label_set_long_mode(l, LV_LABEL_LONG_WRAP);
    lv_obj_set_width(l, lv_disp_get_hor_res(NULL) - 16);
    lv_obj_align(l, LV_ALIGN_TOP_MID, 0, y);
    lv_label_set_text(l, "");
    return l;
}

void ui_build_seat(void) {
    s_tag_name = s_tag_price = s_tag_regular = NULL;   // one display screen at a time
    lv_obj_t *scr = lv_scr_act();
    lv_obj_set_style_bg_color(scr, lv_color_white(), 0);
    s_seat_name = seat_label(scr, &till_font_20, 16);
    s_seat_state = seat_label(scr, &till_font_28, 52);
    lv_obj_set_style_text_color(s_seat_state, lv_color_white(), 0);
    lv_obj_set_style_bg_opa(s_seat_state, LV_OPA_COVER, 0);
    lv_obj_set_style_bg_color(s_seat_state, lv_color_hex(0x9e9e9e), 0);
    s_seat_range = seat_label(scr, &till_font_16, 92);
    s_seat_next = seat_label(scr, &till_font_14, 116);
    lv_coord_t side = LV_MIN(110, lv_disp_get_hor_res(NULL) - 40);
    s_seat_qr = lv_qrcode_create(scr, side, lv_color_black(), lv_color_white());
    lv_obj_align(s_seat_qr, LV_ALIGN_TOP_MID, 0, 146);
    lv_obj_add_flag(s_seat_qr, LV_OBJ_FLAG_HIDDEN);
    s_seat_scan = seat_label(scr, &till_font_14, 146 + side + 4);
    s_status = seat_label(scr, &till_font_14, 0);
    lv_obj_set_style_text_color(s_status, lv_color_hex(0xb00020), 0);
    lv_obj_align(s_status, LV_ALIGN_BOTTOM_MID, 0, -6);
}

static void seat_refresh(const shared_t *cp) {
    if (!cp->has_seat) {   // never read, or no place: no state at all, never "Free"
        lv_label_set_text(s_seat_name, "");
        lv_label_set_text(s_seat_state, "");
        lv_obj_set_style_bg_opa(s_seat_state, LV_OPA_TRANSP, 0);
        lv_label_set_text(s_seat_range, "");
        lv_label_set_text(s_seat_next, "");
        lv_label_set_text(s_seat_scan, "");
        lv_obj_add_flag(s_seat_qr, LV_OBJ_FLAG_HIDDEN);
        return;
    }
    const seat_state_t *st = &cp->seat;
    char t[64];
    lv_label_set_text(s_seat_name, st->name);
    lv_label_set_text(s_seat_state, st->taken ? T(S_SEAT_TAKEN) : T(S_SEAT_FREE));
    lv_obj_set_style_bg_opa(s_seat_state, LV_OPA_COVER, 0);
    lv_obj_set_style_bg_color(s_seat_state, st->taken ? lv_color_hex(0xc62828) : lv_color_hex(0x2e7d32), 0);
    if (st->taken) snprintf(t, sizeof t, T(S_SEAT_RANGE), st->now_from, st->now_to); else t[0] = 0;
    lv_label_set_text(s_seat_range, t);
    if (st->has_next) snprintf(t, sizeof t, T(S_SEAT_NEXT), st->next_from, st->next_to); else snprintf(t, sizeof t, "%s", T(S_SEAT_NO_NEXT));
    lv_label_set_text(s_seat_next, t);
    // the place's space code, as its printed label carries it (SpaceCodeCodec): the app opens the place from it
    char code[sizeof s_seat_code];
    snprintf(code, sizeof code, "deskilo://space?ws=%s&kind=%s&id=%s", st->ws, st->kind, st->id);
    if (strcmp(code, s_seat_code) != 0) {
        snprintf(s_seat_code, sizeof s_seat_code, "%s", code);
        lv_qrcode_update(s_seat_qr, s_seat_code, strlen(s_seat_code));
    }
    lv_obj_clear_flag(s_seat_qr, LV_OBJ_FLAG_HIDDEN);
    lv_label_set_text(s_seat_scan, T(S_SEAT_SCAN));
}

/// #4473 -- the space code the seat display shows ("" before its place is read): the host tests read it.
const char *ui_seat_code(void) { return s_seat_code; }

// ---- #4761 the kiosk: one tile per place of the level, Free or Taken with its time and the next booking; a tile tapped
// opens its card with the place's space code, which the person scans with their own app to check in or book ----
#define KIOSK_CARD_MS 60000   // an open card closes by itself: the next person finds the wall
static lv_obj_t *s_kiosk_grid, *s_kiosk_title, *s_kiosk_hint, *s_kiosk_more, *s_kiosk_card, *s_kiosk_card_qr;
static lv_obj_t *s_kiosk_tiles[KIOSK_PLACES_MAX];
static lv_timer_t *s_kiosk_card_timer;
static char s_kiosk_code[128];
static char s_kiosk_card_id[40];   // the place the open card shows: it follows that place, not a position

// grey until read, red taken, green free: the seat display's colours
static lv_color_t kiosk_color(bool read, bool taken) {
    return !read ? lv_color_hex(0x9e9e9e) : taken ? lv_color_hex(0xc62828) : lv_color_hex(0x2e7d32);
}

// the state of place [p] in words: Free, or Taken with the booking's time; and the next booking today
static void kiosk_words(const kiosk_place_t *p, char *state, int scap, char *next, int ncap) {
    if (p->taken) {
        char range[24];
        snprintf(range, sizeof range, T(S_SEAT_RANGE), p->now_from, p->now_to);
        snprintf(state, scap, "%s  %s", T(S_SEAT_TAKEN), range);
    } else snprintf(state, scap, "%s", T(S_SEAT_FREE));
    if (p->has_next) snprintf(next, ncap, T(S_SEAT_NEXT), p->next_from, p->next_to);
    else snprintf(next, ncap, "%s", T(S_SEAT_NO_NEXT));
}

static void kiosk_card_close(void) {
    if (s_kiosk_card) { lv_obj_del(s_kiosk_card); s_kiosk_card = s_kiosk_card_qr = NULL; }
    if (s_kiosk_card_timer) { lv_timer_del(s_kiosk_card_timer); s_kiosk_card_timer = NULL; }
    s_kiosk_code[0] = 0;
    s_kiosk_card_id[0] = 0;
}

static void kiosk_card_close_cb(lv_event_t *e) { kiosk_card_close(); }
static void kiosk_card_timer_cb(lv_timer_t *t) { s_kiosk_card_timer = NULL; kiosk_card_close(); }

void ui_kiosk_open(int i) {
    kiosk_card_close();
    if (!s_last || !s_last->has_kiosk || i < 0 || i >= s_last->kiosk.n) return;
    const kiosk_t *k = &s_last->kiosk;
    const kiosk_place_t *p = &k->places[i];
    lv_coord_t w = lv_disp_get_hor_res(NULL), h = lv_disp_get_ver_res(NULL);
    s_kiosk_card = lv_obj_create(lv_scr_act());   // over the wall: a tap anywhere outside the card closes it
    lv_obj_set_size(s_kiosk_card, w, h);
    lv_obj_set_style_bg_color(s_kiosk_card, lv_color_black(), 0);
    lv_obj_set_style_bg_opa(s_kiosk_card, LV_OPA_50, 0);
    lv_obj_set_style_border_width(s_kiosk_card, 0, 0);
    lv_obj_set_style_radius(s_kiosk_card, 0, 0);
    lv_obj_clear_flag(s_kiosk_card, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_add_event_cb(s_kiosk_card, kiosk_card_close_cb, LV_EVENT_CLICKED, NULL);
    lv_obj_t *box = lv_obj_create(s_kiosk_card);
    lv_coord_t side = LV_MIN(280, h - 190);
    lv_obj_set_size(box, LV_MIN(w - 24, side + 160), side + 170);
    lv_obj_center(box);
    lv_obj_clear_flag(box, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_add_flag(box, LV_OBJ_FLAG_CLICKABLE);   // a tap on the card itself keeps it open
    char state[48], next[48];
    kiosk_words(p, state, sizeof state, next, sizeof next);
    lv_obj_t *name = lv_label_create(box);
    lv_obj_set_style_text_font(name, &till_font_28, 0);
    lv_label_set_text(name, p->name);
    lv_obj_align(name, LV_ALIGN_TOP_MID, 0, 0);
    lv_obj_t *st = lv_label_create(box);
    lv_obj_set_style_text_font(st, &till_font_20, 0);
    lv_obj_set_style_text_color(st, kiosk_color(true, p->taken), 0);
    lv_label_set_text(st, state);
    lv_obj_align(st, LV_ALIGN_TOP_MID, 0, 38);
    kiosk_space_code(k, i, s_kiosk_code, sizeof s_kiosk_code);
    snprintf(s_kiosk_card_id, sizeof s_kiosk_card_id, "%s", p->id);
    s_kiosk_card_qr = lv_qrcode_create(box, side, lv_color_black(), lv_color_white());
    lv_qrcode_update(s_kiosk_card_qr, s_kiosk_code, strlen(s_kiosk_code));
    lv_obj_align(s_kiosk_card_qr, LV_ALIGN_TOP_MID, 0, 70);
    lv_obj_t *nx = lv_label_create(box);
    lv_obj_set_style_text_font(nx, &till_font_16, 0);
    lv_label_set_text(nx, next);
    lv_obj_align(nx, LV_ALIGN_TOP_MID, 0, 74 + side);
    lv_obj_t *scan = lv_label_create(box);
    lv_obj_set_style_text_font(scan, &till_font_16, 0);
    lv_label_set_text(scan, T(S_SEAT_SCAN));
    lv_obj_align(scan, LV_ALIGN_TOP_MID, 0, 100 + side);
    lv_obj_t *x = lv_btn_create(box);
    lv_obj_set_size(x, 48, 40);
    lv_obj_align(x, LV_ALIGN_TOP_RIGHT, 8, -8);
    lv_obj_add_event_cb(x, kiosk_card_close_cb, LV_EVENT_CLICKED, NULL);
    lv_label_set_text(lv_label_create(x), LV_SYMBOL_CLOSE);
    s_kiosk_card_timer = lv_timer_create(kiosk_card_timer_cb, KIOSK_CARD_MS, NULL);
    lv_timer_set_repeat_count(s_kiosk_card_timer, 1);
}

static void kiosk_tile_cb(lv_event_t *e) { ui_kiosk_open((int)(intptr_t)lv_event_get_user_data(e)); }

// a line of a tile: a text longer than the tile scrolls through it, so the wall never shows a word cut short
static lv_obj_t *kiosk_tile_label(lv_obj_t *tile, const lv_font_t *font, lv_coord_t y) {
    lv_obj_t *l = lv_label_create(tile);
    lv_obj_set_style_text_font(l, font, 0);
    lv_obj_set_style_text_color(l, lv_color_white(), 0);
    lv_label_set_long_mode(l, LV_LABEL_LONG_SCROLL_CIRCULAR);
    lv_obj_set_width(l, lv_pct(100));
    lv_obj_align(l, LV_ALIGN_TOP_LEFT, 0, y);
    lv_label_set_text(l, "");
    return l;
}

void ui_build_kiosk(void) {
    s_tag_name = s_tag_price = s_tag_regular = NULL;   // one display screen at a time
    s_seat_name = NULL;
    lv_obj_t *scr = lv_scr_act();
    lv_coord_t w = lv_disp_get_hor_res(NULL), h = lv_disp_get_ver_res(NULL);
    bool large = w >= 800;
    lv_obj_set_style_bg_color(scr, lv_color_hex(0xf4f5f7), 0);
    lv_obj_clear_flag(scr, LV_OBJ_FLAG_SCROLLABLE);
    lv_obj_t *bar = lv_obj_create(scr);   // the level's name on a dark band
    lv_obj_set_size(bar, w, large ? 64 : 36);
    lv_obj_align(bar, LV_ALIGN_TOP_MID, 0, 0);
    lv_obj_set_style_bg_color(bar, lv_color_hex(0x101820), 0);
    lv_obj_set_style_radius(bar, 0, 0);
    lv_obj_set_style_border_width(bar, 0, 0);
    lv_obj_clear_flag(bar, LV_OBJ_FLAG_SCROLLABLE);
    s_kiosk_title = lv_label_create(bar);
    lv_obj_set_style_text_font(s_kiosk_title, large ? &till_font_28 : &till_font_20, 0);
    lv_obj_set_style_text_color(s_kiosk_title, lv_color_white(), 0);
    lv_label_set_text(s_kiosk_title, "");
    lv_obj_align(s_kiosk_title, LV_ALIGN_LEFT_MID, 4, 0);
    s_kiosk_hint = lv_label_create(scr);
    lv_obj_set_style_text_font(s_kiosk_hint, large ? &till_font_16 : &till_font_14, 0);
    lv_label_set_long_mode(s_kiosk_hint, LV_LABEL_LONG_WRAP);   // two lines on a small board
    lv_obj_set_width(s_kiosk_hint, w - 16);
    lv_obj_align(s_kiosk_hint, LV_ALIGN_TOP_LEFT, 8, (large ? 64 : 36) + 6);
    lv_label_set_text(s_kiosk_hint, "");
    lv_coord_t top = (large ? 64 : 36) + (large ? 34 : 44), bottom = large ? 36 : 28;
    s_kiosk_grid = lv_obj_create(scr);   // the places, row after row; more than one screen scrolls
    lv_obj_set_size(s_kiosk_grid, w, h - top - bottom);
    lv_obj_align(s_kiosk_grid, LV_ALIGN_TOP_MID, 0, top);
    lv_obj_set_style_bg_opa(s_kiosk_grid, LV_OPA_TRANSP, 0);
    lv_obj_set_style_border_width(s_kiosk_grid, 0, 0);
    lv_obj_set_style_pad_all(s_kiosk_grid, 8, 0);
    lv_obj_set_style_pad_gap(s_kiosk_grid, 8, 0);
    lv_obj_set_flex_flow(s_kiosk_grid, LV_FLEX_FLOW_ROW_WRAP);
    int cols = LV_MAX(2, (w - 16) / (large ? 190 : 150));
    lv_coord_t tw = (w - 16 - (cols - 1) * 8) / cols, th = large ? 104 : 72;
    for (int i = 0; i < KIOSK_PLACES_MAX; i++) {
        lv_obj_t *t = lv_btn_create(s_kiosk_grid);
        lv_obj_set_size(t, tw, th);
        lv_obj_set_style_bg_color(t, kiosk_color(false, false), 0);
        lv_obj_set_style_pad_all(t, large ? 10 : 6, 0);
        lv_obj_add_event_cb(t, kiosk_tile_cb, LV_EVENT_CLICKED, (void *)(intptr_t)i);
        kiosk_tile_label(t, large ? &till_font_20 : &till_font_16, 0);                  // the name
        kiosk_tile_label(t, large ? &till_font_16 : &till_font_14, large ? 32 : 22);   // Free, or Taken with the time
        kiosk_tile_label(t, &till_font_14, large ? 58 : 40);                            // the next booking
        lv_obj_add_flag(t, LV_OBJ_FLAG_HIDDEN);
        s_kiosk_tiles[i] = t;
    }
    s_kiosk_more = lv_label_create(scr);
    lv_obj_set_style_text_font(s_kiosk_more, &till_font_14, 0);
    lv_obj_align(s_kiosk_more, LV_ALIGN_BOTTOM_LEFT, 8, -8);
    lv_label_set_text(s_kiosk_more, "");
    s_status = lv_label_create(scr);
    lv_obj_set_style_text_font(s_status, &till_font_14, 0);
    lv_obj_set_style_text_color(s_status, lv_color_hex(0xb00020), 0);
    lv_obj_align(s_status, LV_ALIGN_BOTTOM_RIGHT, -8, -8);
    lv_label_set_text(s_status, "");
}

static void kiosk_refresh(const shared_t *cp) {
    const kiosk_t *k = &cp->kiosk;
    int n = cp->has_kiosk ? k->n : 0;   // never read, or no level: no place at all, never "Free"
    lv_label_set_text(s_kiosk_title, cp->has_kiosk ? k->level : "");
    lv_label_set_text(s_kiosk_hint, n ? T(S_KIOSK_TAP) : "");
    lv_label_set_text(s_kiosk_more, cp->has_kiosk && k->more ? T(S_KIOSK_MORE) : "");
    bool card_still_there = false;
    for (int i = 0; i < KIOSK_PLACES_MAX; i++) {
        lv_obj_t *t = s_kiosk_tiles[i];
        if (i >= n) { lv_obj_add_flag(t, LV_OBJ_FLAG_HIDDEN); continue; }
        const kiosk_place_t *p = &k->places[i];
        char state[48], next[48];
        kiosk_words(p, state, sizeof state, next, sizeof next);
        lv_obj_set_style_bg_color(t, kiosk_color(true, p->taken), 0);
        lv_label_set_text(lv_obj_get_child(t, 0), p->name);
        lv_label_set_text(lv_obj_get_child(t, 1), state);
        lv_label_set_text(lv_obj_get_child(t, 2), next);
        lv_obj_clear_flag(t, LV_OBJ_FLAG_HIDDEN);
        if (s_kiosk_card_id[0] && !strcmp(p->id, s_kiosk_card_id)) card_still_there = true;
    }
    if (s_kiosk_card && !card_still_there) kiosk_card_close();   // its place is gone from the level
}

const char *ui_kiosk_code(void) { return s_kiosk_code; }

void ui_refresh(const shared_t *cp) {
    // #4589: [cp] is the caller's own static copy (refresh_cb, ui_send): read in place, never copied onto this stack
    s_last = cp;
    link_refresh(cp);   // #4519
    lv_label_set_text(s_status, cp->status);
    if (s_tag_name) { tag_refresh(cp); return; }   // #4472
    if (s_seat_name) { seat_refresh(cp); return; }   // #4473
    if (s_kiosk_grid) { kiosk_refresh(cp); return; }   // #4761
    char m[40];
    if (s_roll_list) {   // roll
        basket_rows(s_roll_list, cp);
        if (cp->has_roll) {
            money(m, sizeof m, cp->roll.total_minor, cp->roll.currency);
            char tt[64]; snprintf(tt, sizeof tt, T(S_TOTAL), m);
            lv_label_set_text(s_total, tt);
        } else lv_label_set_text(s_total, "");
        return;
    }
    lay_apply(cp);   // #4589
    if (s_till_lines) basket_rows(s_till_lines, cp);   // #4675
    s_products = cp->n_products < FIXED_KEYS ? cp->n_products : FIXED_KEYS;
    for (int i = 0; i < FIXED_KEYS; i++) {   // till
        if (i < cp->n_products) {
            char a[24];
            money(a, sizeof a, cp->products[i].price_minor, "");
            char txt[96]; snprintf(txt, sizeof txt, "%s\n%d.%02d", cp->products[i].name, cp->products[i].price_minor / 100, cp->products[i].price_minor % 100);
            lv_label_set_text(lv_obj_get_child(s_keys[i], 0), txt);
            if (!s_keypad_on && !s_lay_on) lv_obj_clear_flag(s_keys[i], LV_OBJ_FLAG_HIDDEN);
        } else lv_obj_add_flag(s_keys[i], LV_OBJ_FLAG_HIDDEN);
    }
    if (cp->unconfirmed) {   // #4508: the keys pressed, at once, from the board's prices; "..." until the server confirms
        money(m, sizeof m, cp->shown_total, cp->roll.currency);
        char tt[88]; snprintf(tt, sizeof tt, T(S_BASKET), cp->shown_items, m);
        strncat(tt, " ...", sizeof tt - strlen(tt) - 1);
        lv_label_set_text(s_basket_label, tt);
    } else if (cp->has_roll) {
        money(m, sizeof m, cp->roll.total_minor, cp->roll.currency);
        int items = 0;
        for (int i = 0; i < cp->roll.n; i++) items += atoi(cp->roll.lines[i].qty);
        char tt[80]; snprintf(tt, sizeof tt, T(S_BASKET), items, m);
        lv_label_set_text(s_basket_label, tt);
    } else lv_label_set_text(s_basket_label, "");
    // the payment: Pay only on a priced basket while selling; the cash count while counting; Ask again while uncertain
    bool payable = cp->phase == PH_SELL && cp->has_roll && cp->roll.total_minor > 0 && !cp->unconfirmed;
    if (payable) lv_obj_clear_state(s_pay, LV_STATE_DISABLED); else lv_obj_add_state(s_pay, LV_STATE_DISABLED);
    if (cp->phase == PH_UNCERTAIN) { lv_obj_add_flag(s_pay, LV_OBJ_FLAG_HIDDEN); lv_obj_clear_flag(s_retry, LV_OBJ_FLAG_HIDDEN); lv_obj_move_foreground(s_retry); }
    else { if (!s_lay_on) lv_obj_clear_flag(s_pay, LV_OBJ_FLAG_HIDDEN); lv_obj_add_flag(s_retry, LV_OBJ_FLAG_HIDDEN); }
    if (s_lay_on) lay_refresh(cp, payable);
    if (cp->phase == PH_CASH) cash_open(cp->due, cp->roll.currency); else cash_close();
    session_ui_refresh(cp, &s_port);   // #4457
}


void ui_init(const ui_port_t *port) {
    s_port = *port;
    lv_timer_create(trace_box_cb, 300, NULL);
}

void ui_build_not_set_up(void) {
    build_common(T(S_TITLE_TILL));
    lv_label_set_text(s_status, T(S_ST_NOT_SET_UP));
    build_trace_box(60, 58);
}
