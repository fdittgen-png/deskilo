// SPDX-License-Identifier: AGPL-3.0-or-later
// #4456 (E05) host LVGL action tests: the board's own screens (main/ui.c) on a 480 x 320 display in memory, driven by a
// pointer that presses the real buttons, found by their text in each of the five languages:
//   a product key adds the product; Pay cash opens the cash count only on a priced basket;
//   too little cash sends nothing; 2000 given for 1250 shows 7.50 change and sends the cash given;
//   a result that is not known offers Ask again instead of Pay; a refusal is shown in words.
#include <stdio.h>
#include <string.h>
#include "cfg.h"
#include "lvgl.h"
#include "strings.h"
#include "ui.h"
#include "enroll.h"

cfg_t g_cfg = {.role = "till"};
static int failed, passed;
#define CHECK(cond, what) do { if (cond) passed++; else { failed++; printf("FAIL [%s] %s\n", s_lang, what); } } while (0)
static const char *s_lang = "en";

// ---- the recorder behind the port ----
static int sent_kind = -1, sent_index = -1, sent_count;
static int64_t sent_value;
static void rec_send(int kind, int index, int64_t value) { sent_kind = kind; sent_index = index; sent_value = value; sent_count++; }
static int resets, reset_refuses;
static bool rec_reset(char *why, int cap) {
    if (reset_refuses) { snprintf(why, cap, "kept: a payment is not settled"); return false; }
    resets++;
    return true;
}
// the raw touch for the calibration test: four presses at the corners, raw Y following the screen's X right to left
static int raw_step = -1, raw_ticks;
static const int RAW_X[5] = {3500, 3500, 600, 600, 2050}, RAW_Y[5] = {3600, 700, 700, 3600, 2150};   // the corners, then the centre
static bool rec_raw(int *rx, int *ry) {
    if (raw_step < 0 || raw_step > 4) return false;
    int phase = raw_ticks++ % 6;   // per cross: three polls down, three up
    if (phase < 3) { *rx = RAW_X[raw_step]; *ry = RAW_Y[raw_step]; return true; }
    if (phase == 5) raw_step++;
    return false;
}
static touch_cal_t saved_cal;
static int cal_saves;
static void rec_save_cal(const touch_cal_t *c) { saved_cal = *c; cal_saves++; }
// #4589 the published layout the port hands the screen
static board_layout_t test_layout;
static void rec_layout(board_layout_t *out) { *out = test_layout; }
static void forget(void) { sent_kind = sent_index = -1; sent_value = 0; sent_count = 0; }

// ---- a display in memory and a pointer ----
static lv_disp_draw_buf_t draw;
static lv_color_t buf[480 * 40];
static lv_disp_drv_t disp;
static lv_indev_drv_t indev;
static int px, py, pressed;
static void flush(lv_disp_drv_t *d, const lv_area_t *a, lv_color_t *c) { (void)a; (void)c; lv_disp_flush_ready(d); }
static void read(lv_indev_drv_t *d, lv_indev_data_t *data) { (void)d; data->point.x = px; data->point.y = py; data->state = pressed ? LV_INDEV_STATE_PR : LV_INDEV_STATE_REL; }
static void pump(int ms) { for (int t = 0; t < ms; t += 5) { lv_tick_inc(5); lv_timer_handler(); } }

// The first VISIBLE label with [text]: a hidden panel's buttons (the keypad behind the keys) are not on screen.
static lv_obj_t *find(lv_obj_t *o, const char *text) {
    if (lv_obj_has_flag(o, LV_OBJ_FLAG_HIDDEN)) return NULL;
    if (lv_obj_check_type(o, &lv_label_class) && !strcmp(lv_label_get_text(o), text)) return o;
    for (uint32_t i = 0; i < lv_obj_get_child_cnt(o); i++) {
        lv_obj_t *f = find(lv_obj_get_child(o, i), text);
        if (f) return f;
    }
    return NULL;
}
static lv_obj_t *find_prefix(lv_obj_t *o, const char *prefix) {
    if (lv_obj_has_flag(o, LV_OBJ_FLAG_HIDDEN)) return NULL;
    if (lv_obj_check_type(o, &lv_label_class) && !strncmp(lv_label_get_text(o), prefix, strlen(prefix))) return o;
    for (uint32_t i = 0; i < lv_obj_get_child_cnt(o); i++) {
        lv_obj_t *f = find_prefix(lv_obj_get_child(o, i), prefix);
        if (f) return f;
    }
    return NULL;
}
// Presses the button that carries [text], as a finger would: down at its centre, then up. False when not visible.
static bool press(const char *text) {
    lv_obj_t *l = find(lv_scr_act(), text);
    if (!l) return false;
    lv_obj_t *b = lv_obj_get_parent(l);
    for (lv_obj_t *o = b; o; o = lv_obj_get_parent(o)) if (lv_obj_has_flag(o, LV_OBJ_FLAG_HIDDEN)) return false;
    lv_area_t a;
    lv_obj_get_coords(b, &a);
    px = (a.x1 + a.x2) / 2; py = (a.y1 + a.y2) / 2;
    pressed = 1; pump(60);
    pressed = 0; pump(60);
    return true;
}
// Holds the button that carries [text] long enough for a long press, then lets go.
static bool hold(const char *text) {
    lv_obj_t *l = find(lv_scr_act(), text);
    if (!l) return false;
    lv_area_t a;
    lv_obj_get_coords(lv_obj_get_parent(l), &a);
    px = (a.x1 + a.x2) / 2; py = (a.y1 + a.y2) / 2;
    pressed = 1; pump(900);
    pressed = 0; pump(60);
    return true;
}
static bool shown_disabled(const char *text) {
    lv_obj_t *l = find(lv_scr_act(), text);
    return l && lv_obj_has_state(lv_obj_get_parent(l), LV_STATE_DISABLED);
}

static shared_t state(int phase, int total) {
    shared_t s = {0};
    s.n_products = 2;
    snprintf(s.products[0].name, sizeof s.products[0].name, "Coffee");
    s.products[0].price_minor = 250;
    snprintf(s.products[1].name, sizeof s.products[1].name, "Cake");
    s.products[1].price_minor = 1000;
    if (total > 0) {
        s.has_roll = true;
        s.roll.n = 1;
        s.roll.total_minor = total;
        s.roll.revision = 2;
        snprintf(s.roll.currency, sizeof s.roll.currency, "EUR");
        snprintf(s.roll.lines[0].qty, sizeof s.roll.lines[0].qty, "1");
        s.roll.lines[0].gross_minor = total;
    }
    s.phase = phase;
    s.due = total;
    return s;
}

// #4519 -- the board's link: the code keys connect it; a wrong code sends nothing; waiting hides the keys; selling hides it all.
static bool press_top(const char *text) {
    lv_obj_t *l = find(lv_layer_top(), text);
    if (!l) return false;
    lv_obj_t *b = lv_obj_get_parent(l);
    lv_area_t a;
    lv_obj_get_coords(b, &a);
    px = (a.x1 + a.x2) / 2; py = (a.y1 + a.y2) / 2;
    pressed = 1; pump(60);
    pressed = 0; pump(60);
    return true;
}
static void link_screens(void) {
    shared_t s = state(PH_SELL, 0);
    s.link = LINK_ENROLL;
    snprintf(s.status, sizeof s.status, "%s", T(S_ST_CONNECT));
    ui_refresh(&s); pump(50);
    CHECK(find(lv_layer_top(), T(S_ST_CONNECT)) != NULL, "a board to connect asks for its code");
    forget();
    const char *code = "K7M29QXR4TNB";
    bool all = true;
    for (int i = 0; code[i]; i++) { char t[2] = {code[i], 0}; all = press_top(t) && all; }
    CHECK(all, "every symbol of the code has its key");
    press_top(T(S_BTN_CONNECT));
    char n[ENROLL_CODE_LEN + 1];
    enroll_code_normal(code, n);
    CHECK(sent_kind == CMD_CODE && sent_value == enroll_code_pack(n), "the code typed is sent once complete");
    forget();
    press_top("7"); press_top(T(S_BTN_CONNECT));
    CHECK(sent_count == 0 && find(lv_layer_top(), T(S_ST_CODE_BAD)) != NULL, "a code cut short sends nothing and says why");
    s.link = LINK_PENDING;
    ui_refresh(&s); pump(50);
    CHECK(find(lv_layer_top(), T(S_BTN_CONNECT)) == NULL, "waiting for the owner shows no code keys");
    s.link = LINK_SELLING;
    ui_refresh(&s); pump(50);
    CHECK(find(lv_layer_top(), T(S_ST_CONNECT)) == NULL, "a selling board shows the till, not the link");
}

// Taps the button whose label starts with [prefix]; false when none is visible.
static bool press_prefix(const char *prefix) {
    lv_obj_t *l = find_prefix(lv_scr_act(), prefix);
    if (!l) return false;
    lv_area_t a; lv_obj_get_coords(lv_obj_get_parent(l), &a);
    px = (a.x1 + a.x2) / 2; py = (a.y1 + a.y2) / 2; pressed = 1; pump(60); pressed = 0; pump(60);
    return true;
}
static bl_cell_t cell(bl_kind_t kind, int col, int row, int cs, int rs, int arg, bl_fn_t fn, int label) {
    return (bl_cell_t){.kind = kind, .col = col, .row = row, .col_span = cs, .row_span = rs, .arg = arg, .fn = fn, .label = label};
}
// #4589 -- a published layout of two pages: drawn instead of the fixed keys, its tabs, keys and tools work; gone again,
// the fixed screen is back.
static void published_layout(void) {
    memset(&test_layout, 0, sizeof test_layout);
    test_layout.n_pages = 2;
    bl_page_t *d = &test_layout.pages[0], *f = &test_layout.pages[1];
    snprintf(d->name, sizeof d->name, "Drinks");
    snprintf(f->name, sizeof f->name, "Food");
    snprintf(test_layout.labels[0], BL_LABEL, "To the food");
    test_layout.n_labels = 1;
    d->cols = 4; d->rows = 3;
    d->cells[d->n++] = cell(BL_ITEM, 0, 0, 1, 1, 0, BL_FN_OTHER, -1);
    d->cells[d->n++] = cell(BL_ITEM, 1, 0, 1, 1, -1, BL_FN_OTHER, -1);
    d->cells[d->n++] = cell(BL_CATEGORY, 2, 0, 1, 1, 1, BL_FN_OTHER, 0);
    d->cells[d->n++] = cell(BL_TOTAL, 3, 0, 1, 2, -1, BL_FN_OTHER, -1);
    d->cells[d->n++] = cell(BL_BASKET, 0, 1, 2, 1, -1, BL_FN_OTHER, -1);
    d->cells[d->n++] = cell(BL_FUNCTION, 2, 1, 1, 1, -1, BL_FN_PAY_CARD, -1);
    d->cells[d->n++] = cell(BL_FUNCTION, 0, 2, 2, 1, -1, BL_FN_PAY_CASH, -1);
    d->cells[d->n++] = cell(BL_FUNCTION, 2, 2, 2, 1, -1, BL_FN_NEXT, -1);
    f->cols = 4; f->rows = 3;
    f->cells[f->n++] = cell(BL_ITEM, 0, 0, 1, 1, 1, BL_FN_OTHER, -1);
    f->cells[f->n++] = cell(BL_KEYPAD, 1, 0, 3, 3, -1, BL_FN_OTHER, -1);
    f->cells[f->n++] = cell(BL_SCAN, 0, 1, 1, 1, -1, BL_FN_OTHER, -1);

    shared_t s = state(PH_SELL, 0);
    s.layout_rev = 1;
    ui_refresh(&s); pump(50);
    CHECK(find(lv_scr_act(), "Drinks") && find(lv_scr_act(), "Food"), "the pages are tabs");
    CHECK(shown_disabled(T(S_LAY_GONE)), "an item no longer sold is greyed out");
    CHECK(shown_disabled(T(S_LAY_CARD)), "a card key the board cannot take is greyed out with its name");
    CHECK(shown_disabled(T(S_BTN_PAY)), "Take cash waits for a priced basket");
    CHECK(find(lv_scr_act(), T(S_BTN_NEXT)) != NULL, "Next customer at its place");
    forget();
    CHECK(press_prefix("Coffee") && sent_kind == CMD_TAP && sent_index == 0, "an item key sells its product");

    s = state(PH_SELL, 1250);
    s.layout_rev = 1;
    ui_refresh(&s); pump(50);
    char want[64];
    snprintf(want, sizeof want, T(S_TOTAL), "12.50 EUR");
    CHECK(find(lv_scr_act(), want) != NULL, "the total cell shows the total");
    forget();
    CHECK(press(T(S_BTN_PAY)) && sent_kind == CMD_PAY, "Take cash on a priced basket");
    forget();
    CHECK(press(T(S_BTN_NEXT)) && sent_kind == CMD_NEXT, "Next customer sends");

    CHECK(press("To the food") && find_prefix(lv_scr_act(), "Cake") && !find_prefix(lv_scr_act(), "Coffee"), "a category key opens its page");
    CHECK(shown_disabled(T(S_LAY_SCAN)), "a scan field is greyed out with its name");
    press("2");
    forget();
    CHECK(press_prefix("Cake") && sent_kind == CMD_TAP && sent_index == 1 && sent_value == 2, "the keypad cell types the quantity of the next key");
    CHECK(press("Drinks") && find_prefix(lv_scr_act(), "Coffee"), "a tab brings its page back");

    s = state(PH_PAID, 1250);
    s.given = 2000;
    s.layout_rev = 1;
    ui_refresh(&s); pump(50);
    char change[64], line[160];
    snprintf(change, sizeof change, T(S_CHANGE), "7.50 EUR");
    snprintf(line, sizeof line, T(S_TOTAL), "12.50 EUR");
    strncat(line, "\n", sizeof line - strlen(line) - 1);
    strncat(line, change, sizeof line - strlen(line) - 1);
    CHECK(find(lv_scr_act(), line) != NULL, "once paid, the total cell shows the change");

    memset(&test_layout, 0, sizeof test_layout);
    s = state(PH_SELL, 0);
    s.layout_rev = 2;
    ui_refresh(&s); pump(50);
    CHECK(!find(lv_scr_act(), "Drinks") && find_prefix(lv_scr_act(), "Coffee") && find(lv_scr_act(), T(S_BTN_PAY)), "no layout: the fixed screen is back");
}

static void one_language(const char *lang) {
    s_lang = lang;
    strings_set_lang(lang);
    lv_obj_t *scr = lv_obj_create(NULL);
    lv_scr_load(scr);
    static const ui_port_t port = {.send = rec_send, .factory_reset = rec_reset, .raw_touch = rec_raw, .save_cal = rec_save_cal, .layout = rec_layout};
    ui_init(&port);
    ui_build_till();
    link_screens();

    // nothing priced: Pay cannot be pressed
    shared_t s = state(PH_SELL, 0);
    ui_refresh(&s); pump(50);
    CHECK(shown_disabled(T(S_BTN_PAY)), "Pay cash is disabled before a product is priced");
    forget();
    press(T(S_BTN_PAY));
    CHECK(sent_count == 0, "a disabled Pay sends nothing");

    // a product key adds the product
    lv_obj_t *key = find_prefix(lv_scr_act(), "Coffee");
    CHECK(key != NULL, "the product key shows its name");
    forget();
    if (key) {
        lv_area_t a; lv_obj_get_coords(lv_obj_get_parent(key), &a);
        px = (a.x1 + a.x2) / 2; py = (a.y1 + a.y2) / 2; pressed = 1; pump(60); pressed = 0; pump(60);
    }
    CHECK(sent_kind == CMD_TAP && sent_index == 0, "pressing the first key sends it");

    // a priced basket: Pay opens the count
    s = state(PH_SELL, 1250);
    ui_refresh(&s); pump(50);
    forget();
    CHECK(press(T(S_BTN_PAY)) && sent_kind == CMD_PAY, "Pay cash is pressed on a priced basket");

    // the cash count: too little sends nothing; 2000 for 1250 shows 7.50 and sends 2000
    s = state(PH_CASH, 1250);
    ui_refresh(&s); pump(50);
    forget();
    press("1"); press("0"); press("0"); press("0");
    CHECK(shown_disabled(T(S_BTN_CASH_OK)), "Cash received stays disabled for too little");
    press(T(S_BTN_CASH_OK));
    CHECK(sent_kind != CMD_CASH, "too little cash sends nothing");
    press("C"); press("2"); press("0"); press("00");
    CHECK(find_prefix(lv_scr_act(), "") && find(lv_scr_act(), T(S_BTN_CASH_OK)) && !shown_disabled(T(S_BTN_CASH_OK)), "enough cash enables Cash received");
    char want[160];
    snprintf(want, sizeof want, T(S_CASH_LINES), "12.50 EUR", "20.00 EUR", "7.50 EUR");
    CHECK(find(lv_scr_act(), want) != NULL, "the count shows total, given and the change");
    forget();
    press(T(S_BTN_CASH_OK));
    CHECK(sent_kind == CMD_CASH && sent_index == 1 && sent_value == 2000, "Cash received sends the cash given");

    // a result not known: Ask again instead of Pay
    s = state(PH_UNCERTAIN, 1250);
    snprintf(s.status, sizeof s.status, "%s", T(S_ST_UNKNOWN));
    ui_refresh(&s); pump(50);
    CHECK(find(lv_scr_act(), T(S_ST_UNKNOWN)) != NULL, "the status says the result is not known");
    forget();
    CHECK(!press(T(S_BTN_PAY)), "Pay is not offered while the result is not known");
    CHECK(press(T(S_BTN_RETRY)) && sent_kind == CMD_RETRY, "Ask again is offered and sends");

    // a refusal in words
    s = state(PH_SELL, 1250);
    snprintf(s.status, sizeof s.status, T(S_ST_NOT_PAID), "DKL01 this operation is not supported here");
    ui_refresh(&s); pump(50);
    CHECK(find(lv_scr_act(), s.status) != NULL, "a refusal is shown with its code and words");
    // the update button reads the products again
    forget();
    CHECK(press(LV_SYMBOL_REFRESH) && sent_kind == CMD_REFRESH, "the update button asks for the products again");

    // the keypad: 3 typed, back on the items the switch says x3, the next product goes with 3
    s = state(PH_SELL, 0);
    ui_refresh(&s); pump(50);
    CHECK(press(T(S_BTN_KEYPAD)), "the 123 switch shows the keypad");
    press("3");
    CHECK(press(T(S_BTN_ITEMS)), "the switch goes back to the items");
    CHECK(find(lv_scr_act(), "x3") != NULL, "the switch shows the quantity waiting");
    forget();
    lv_obj_t *k2 = find_prefix(lv_scr_act(), "Cake");
    if (k2) {
        lv_area_t a; lv_obj_get_coords(lv_obj_get_parent(k2), &a);
        px = (a.x1 + a.x2) / 2; py = (a.y1 + a.y2) / 2; pressed = 1; pump(60); pressed = 0; pump(60);
    }
    CHECK(sent_kind == CMD_TAP && sent_index == 1 && sent_value == 3, "the next product goes with the quantity typed");
    CHECK(find(lv_scr_act(), T(S_BTN_KEYPAD)) != NULL, "and the quantity is used once");
    published_layout();
}

// #4508 -- every object of [o] lies on the [w] x [h] glass and none of its words overlaps [qr]; true when so.
static bool laid_out(lv_obj_t *o, const lv_area_t *qr, lv_coord_t w, lv_coord_t h) {
    for (uint32_t i = 0; i < lv_obj_get_child_cnt(o); i++) {
        lv_obj_t *c = lv_obj_get_child(o, i);
        lv_area_t a;
        lv_obj_get_coords(c, &a);
        if (a.x1 < 0 || a.y1 < 0 || a.x2 >= w || a.y2 >= h) {
            printf("  off the glass: %s %d,%d-%d,%d\n", lv_obj_check_type(c, &lv_label_class) ? lv_label_get_text(c) : "(obj)", a.x1, a.y1, a.x2, a.y2);
            return false;
        }
        if (qr && lv_obj_check_type(c, &lv_label_class) && a.x1 <= qr->x2 && a.x2 >= qr->x1 && a.y1 <= qr->y2 && a.y2 >= qr->y1) {
            printf("  on the QR: %s %d,%d-%d,%d\n", lv_label_get_text(c), a.x1, a.y1, a.x2, a.y2);
            return false;
        }
        if (!laid_out(c, qr, w, h)) return false;
    }
    return true;
}

static lv_obj_t *find_qr(lv_obj_t *o) {
    for (uint32_t i = 0; i < lv_obj_get_child_cnt(o); i++) {
        lv_obj_t *c = lv_obj_get_child(o, i);
        if (lv_obj_check_type(c, &lv_qrcode_class)) return c;
        lv_obj_t *in = find_qr(c);
        if (in) return in;
    }
    return NULL;
}

static void pairing(void) {
    s_lang = "pairing";
    strings_set_lang("de");
    const char *code = "deskilo-device:v1?id=11111111-1111-4111-8111-111111111111&board=lcdwiki_e32r40t_v1&fw=a7e83a3-dirty&fp=AB12-CD34&h=ab12cd3400000000000000000000000000000000000000000000000000000000";
    ui_toggle_pairing(code, "AB12-CD34", "3DNGP-UM7BF");
    pump(50);
    CHECK(ui_pairing_shown(), "the pairing code is shown");
    CHECK(find_prefix(lv_layer_top(), T(S_PAIR_TITLE)) != NULL, "with what to do, in the board's language");
    CHECK(find_qr(lv_layer_top()) != NULL, "and a QR code");
    CHECK(find_prefix(lv_layer_top(), "3DNGP-UM7BF") != NULL, "and its readable code beside it (#4466)");
    lv_area_t q;
    lv_obj_update_layout(lv_layer_top());
    lv_obj_get_coords(find_qr(lv_layer_top()), &q);
    CHECK(laid_out(lv_layer_top(), &q, 480, 320), "the QR and its words fit the 480 x 320 glass, no word on the QR (#4508)");
    CHECK(q.x2 - q.x1 >= 200, "and the QR is large enough to scan");
    ui_toggle_pairing(NULL, NULL, NULL);
    pump(50);
    CHECK(!ui_pairing_shown(), "shown again, it closes");
}

// #4474 -- the pairing screen on the ideaspark's portrait 170x320: the QR and its words fit on the glass.
static lv_disp_draw_buf_t draw2;
static lv_color_t buf2[170 * 40];
static lv_disp_drv_t disp2;
static void portrait_pairing(void) {
    s_lang = "portrait";
    strings_set_lang("fr");
    lv_disp_draw_buf_init(&draw2, buf2, NULL, 170 * 40);
    lv_disp_drv_init(&disp2);
    disp2.hor_res = 170; disp2.ver_res = 320; disp2.flush_cb = flush; disp2.draw_buf = &draw2;
    lv_disp_t *d = lv_disp_drv_register(&disp2);
    lv_disp_t *was = lv_disp_get_default();
    lv_disp_set_default(d);
    ui_toggle_pairing("deskilo-device:v1?id=11111111-1111-4111-8111-111111111111&board=ideaspark_st7789_v1&fw=a7e83a3-dirty&fp=AB12-CD34&h=ab12cd3400000000000000000000000000000000000000000000000000000000", "AB12-CD34", "3DNGP-UN9CG");
    pump(50);
    lv_obj_t *top = lv_disp_get_layer_top(d);
    lv_obj_update_layout(top);
    lv_obj_t *code = find_qr(top);
    bool qr = code != NULL, inside = false;
    if (qr) { lv_area_t q; lv_obj_get_coords(code, &q); inside = laid_out(top, &q, 170, 320); }
    CHECK(qr, "the QR is drawn on the portrait screen");
    CHECK(inside, "and it and its words fit on the 170 x 320 glass");
    ui_toggle_pairing(NULL, NULL, NULL);
    lv_disp_set_default(was);
}

// #4675 -- the till on the 10.1 in 1024 x 600 glass: the keys fill its left, the basket's lines stand on its right, each
// line with its quantity, label and amount, none over a key and all on the glass; a small glass keeps its total line only.
static lv_disp_draw_buf_t draw3;
static lv_color_t buf3[1024 * 40];
static lv_disp_drv_t disp3;
static void large_glass_till(void) {
    s_lang = "large";
    strings_set_lang("en");
    lv_disp_draw_buf_init(&draw3, buf3, NULL, 1024 * 40);
    lv_disp_drv_init(&disp3);
    disp3.hor_res = 1024; disp3.ver_res = 600; disp3.flush_cb = flush; disp3.draw_buf = &draw3;
    lv_disp_t *d = lv_disp_drv_register(&disp3);
    lv_disp_t *was = lv_disp_get_default();
    lv_disp_set_default(d);
    lv_obj_t *scr = lv_obj_create(NULL);
    lv_scr_load(scr);
    static const ui_port_t port = {.send = rec_send, .factory_reset = rec_reset, .raw_touch = rec_raw, .save_cal = rec_save_cal, .layout = rec_layout};
    ui_init(&port);
    ui_build_till();
    shared_t s = state(PH_SELL, 250);
    snprintf(s.roll.lines[0].label, sizeof s.roll.lines[0].label, "Coffee");
    ui_refresh(&s); pump(50);
    lv_obj_update_layout(scr);
    lv_obj_t *key = find_prefix(scr, "Coffee\n"), *line = find_prefix(scr, "1 x Coffee");
    CHECK(key != NULL && line != NULL, "the key and the basket's line are both shown");
    if (key && line) {
        lv_area_t k, l;
        lv_obj_get_coords(lv_obj_get_parent(key), &k);
        lv_obj_get_coords(line, &l);
        CHECK(k.x2 < l.x1, "the line stands right of the keys, never over one");
        CHECK(k.x2 - k.x1 > 112, "the keys are larger than on the 4 in glass");
        CHECK(l.x2 < 1024 && l.y2 < 600 && k.y2 < 600, "the keys and the line fit on the 1024 x 600 glass");
    }
    // a published layout takes the screen: the basket's lines go with the fixed keys
    memset(&test_layout, 0, sizeof test_layout);
    test_layout.n_pages = 1;
    bl_page_t *p = &test_layout.pages[0];
    snprintf(p->name, sizeof p->name, "Drinks");
    p->cols = 2; p->rows = 2;
    p->cells[p->n++] = cell(BL_ITEM, 0, 0, 1, 1, 0, BL_FN_OTHER, -1);
    p->cells[p->n++] = cell(BL_FUNCTION, 1, 0, 1, 1, -1, BL_FN_PAY_CASH, -1);
    p->cells[p->n++] = cell(BL_FUNCTION, 0, 1, 2, 1, -1, BL_FN_NEXT, -1);
    CHECK(board_layout_sells(&test_layout), "the layout sells");
    s.layout_rev = 7;
    ui_refresh(&s); pump(50);
    // the finders skip what is hidden: the line is not shown any more, the layout's key is
    CHECK(find(scr, T(S_BTN_PAY)) != NULL, "the published layout is drawn");
    CHECK(!find_prefix(scr, "1 x Coffee"), "under a published layout the basket's lines are hidden with the fixed keys");
    memset(&test_layout, 0, sizeof test_layout);
    lv_disp_set_default(was);
}

// #4455 terminal_pending_record_guard: the settings' Clear setup erases nothing while a payment is not settled, and says so
static void reset_guard(void) {
    s_lang = "reset_guard";
    strings_set_lang("en");
    lv_obj_t *scr = lv_obj_create(NULL);
    lv_scr_load(scr);
    static const ui_port_t port = {.send = rec_send, .factory_reset = rec_reset, .raw_touch = rec_raw, .save_cal = rec_save_cal, .layout = rec_layout};
    ui_init(&port);
    ui_build_till();
    shared_t s = state(PH_SELL, 0);
    ui_refresh(&s); pump(50);
    CHECK(hold(LV_SYMBOL_SETTINGS), "the settings open on a long press");
    resets = 0; reset_refuses = 1;
    CHECK(hold(T(S_BTN_CLEAR)), "Clear setup is there");
    CHECK(resets == 0 && find(lv_scr_act(), "kept: a payment is not settled"), "a payment not settled: the setup is kept, and the panel says why");
    reset_refuses = 0;
    CHECK(hold(T(S_BTN_CLEAR)) && resets == 1, "nothing pending: the setup is cleared");
}

static void calibration(void) {
    s_lang = "calibration";
    strings_set_lang("en");
    raw_step = 0; raw_ticks = 0; cal_saves = 0;
    ui_calibrate();
    pump(2000);
    CHECK(cal_saves == 1, "five touches give one calibration");
    CHECK(saved_cal.swap == 1, "the raw axis that follows the screen's X is found (Y here)");
    CHECK(saved_cal.rx0 == 3600 && saved_cal.rx1 == 700, "the left and right crosses give the X range");
    CHECK(saved_cal.ry0 == 3500 && saved_cal.ry1 == 600, "the top and bottom crosses give the Y range");
}


// #4472 -- the price tag on every board's glass (the ideaspark's 170 x 320, the 2.8 in 320 x 240, the 4 in 480 x 320,
// the CrowPanel's 1024 x 600), in the five languages: the item's name and its price, large and inside the glass; no
// item chosen says so; a read that failed keeps the price and says for how long; a promotion shows both prices.
#define TAG_SIZES 4
static const int k_tag_w[TAG_SIZES] = {170, 320, 480, 1024}, k_tag_h[TAG_SIZES] = {320, 240, 320, 600};
static lv_disp_draw_buf_t draw_tag[TAG_SIZES];
static lv_color_t buf_tag[TAG_SIZES][1024 * 40];
static lv_disp_drv_t disp_tag[TAG_SIZES];
static lv_disp_t *tag_disp[TAG_SIZES];

static void price_tag_on(int w, int h, const char *lang) {
    static char where[32];
    snprintf(where, sizeof where, "tag %s %dx%d", lang, w, h);
    s_lang = where;
    strings_set_lang(lang);
    lv_obj_t *scr = lv_obj_create(NULL);
    lv_scr_load(scr);
    ui_build_tag();
    static shared_t s;
    memset(&s, 0, sizeof s);
    s.link = LINK_SELLING;
    s.has_tag = true;
    s.tag_stale_min = -1;
    snprintf(s.tag.name, sizeof s.tag.name, "Espresso");
    snprintf(s.tag.currency, sizeof s.tag.currency, "EUR");
    s.tag.price_minor = 250;
    s.tag.regular_minor = -1;
    ui_refresh(&s); pump(50);
    lv_obj_update_layout(scr);
    lv_obj_t *name = find(scr, "Espresso"), *price = find_prefix(scr, "2.50");
    if (!price) price = find_prefix(scr, "EUR");
    CHECK(name != NULL && price != NULL, "the tag shows its item's name and its price");
    if (name && price) {
        lv_area_t n, p;
        lv_obj_get_coords(name, &n);
        lv_obj_get_coords(price, &p);
        CHECK(n.x1 >= 0 && n.x2 <= w && p.x1 >= 0 && p.x2 <= w && p.y2 <= h, "both fit on the glass");
        CHECK(n.y2 <= p.y1, "the name stands above the price");
    }
    s.has_tag = false;
    snprintf(s.status, sizeof s.status, "%s", T(S_ST_TAG_NONE));
    ui_refresh(&s); pump(50);
    CHECK(find(scr, T(S_ST_TAG_NONE)) && !find(scr, "Espresso"), "no item chosen: said, and no old price stands");
    snprintf(s.status, sizeof s.status, "%s", T(S_ST_TAG_GONE));
    ui_refresh(&s); pump(50);
    lv_obj_update_layout(scr);
    lv_obj_t *gone = find(scr, T(S_ST_TAG_GONE));
    CHECK(gone != NULL && !find(scr, "Espresso"), "an item no longer sold: said, and no old price stands");
    if (gone) {
        lv_area_t g;
        lv_obj_get_coords(gone, &g);
        CHECK(g.x1 >= 0 && g.x2 <= w && g.y2 <= h, "the words fit on the glass");
    }
    s.has_tag = true;
    s.tag_stale_min = 4;
    char stale[96];
    snprintf(stale, sizeof stale, T(S_ST_TAG_STALE), 4);
    snprintf(s.status, sizeof s.status, "%s", stale);
    ui_refresh(&s); pump(50);
    CHECK(find(scr, "Espresso") && find(scr, stale), "a failed read keeps the price and says for how long");
    // #4681 a promotion: its price large, the regular price above it, struck through, both inside the glass
    s.tag_stale_min = -1;
    s.status[0] = 0;
    s.tag.price_minor = 200;
    s.tag.regular_minor = 250;
    ui_refresh(&s); pump(50);
    lv_obj_update_layout(scr);
    lv_obj_t *promo = find_prefix(scr, "2.00"), *regular = find_prefix(scr, "2.50");
    if (!promo) promo = find_prefix(scr, "EUR 2.00");
    CHECK(promo != NULL && regular != NULL, "a promotion shows its price and the regular price");
    if (promo && regular) {
        lv_area_t a, b;
        lv_obj_get_coords(regular, &a);
        lv_obj_get_coords(promo, &b);
        CHECK(a.y2 <= b.y1 && a.x1 >= 0 && a.x2 <= w && b.x2 <= w && b.y2 <= h,
              "the regular price stands above the promotion's, both inside the glass");
        CHECK(lv_obj_get_style_text_decor(regular, 0) & LV_TEXT_DECOR_STRIKETHROUGH, "the regular price is struck through");
    }
    s.tag.regular_minor = -1;
    ui_refresh(&s); pump(50);
    CHECK(!find_prefix(scr, "2.50"), "the promotion over, the regular price is gone");
}

static void price_tag(void) {
    const char *langs[] = {"en", "de", "fr", "es", "it"};
    for (int i = 0; i < TAG_SIZES; i++) {
        lv_disp_draw_buf_init(&draw_tag[i], buf_tag[i], NULL, k_tag_w[i] * 40);
        lv_disp_drv_init(&disp_tag[i]);
        disp_tag[i].hor_res = k_tag_w[i]; disp_tag[i].ver_res = k_tag_h[i];
        disp_tag[i].flush_cb = flush; disp_tag[i].draw_buf = &draw_tag[i];
        tag_disp[i] = lv_disp_drv_register(&disp_tag[i]);
        lv_disp_set_default(tag_disp[i]);
        for (int l = 0; l < 5; l++) price_tag_on(k_tag_w[i], k_tag_h[i], langs[l]);
    }
    strings_set_lang("en");
    lv_disp_set_default(tag_disp[0]);   // the seat display below is drawn on the ideaspark's 170 x 320, as before
}


// #4473 -- the seat display on the same glass: a free place, its code; a taken one with its time and the next booking;
// a place not read shows no state, never "Free".
static void seat_display(void) {
    s_lang = "seat";
    strings_set_lang("en");
    lv_obj_t *scr = lv_obj_create(NULL);
    lv_scr_load(scr);
    ui_build_seat();
    static shared_t s;
    memset(&s, 0, sizeof s);
    s.link = LINK_SELLING;
    s.seat_stale_min = -1;
    ui_refresh(&s); pump(50);
    CHECK(!find(scr, T(S_SEAT_FREE)) && !find(scr, T(S_SEAT_TAKEN)), "a place not read shows no state, never Free");
    s.has_seat = true;
    snprintf(s.seat.name, sizeof s.seat.name, "Window seat");
    snprintf(s.seat.kind, sizeof s.seat.kind, "seat");
    snprintf(s.seat.id, sizeof s.seat.id, "11111111-1111-4111-8111-111111111111");
    snprintf(s.seat.ws, sizeof s.seat.ws, "22222222-2222-4222-8222-222222222222");
    ui_refresh(&s); pump(50);
    CHECK(find(scr, "Window seat") && find(scr, T(S_SEAT_FREE)) && find(scr, T(S_SEAT_NO_NEXT)), "a free place: its name, Free, nothing else today");
    CHECK(!strcmp(ui_seat_code(), "deskilo://space?ws=22222222-2222-4222-8222-222222222222&kind=seat&id=11111111-1111-4111-8111-111111111111"),
          "its QR is the place's space code, as the printed labels carry it");
    s.seat.taken = true;
    snprintf(s.seat.now_from, 6, "09:00"); snprintf(s.seat.now_to, 6, "12:30");
    s.seat.has_next = true;
    snprintf(s.seat.next_from, 6, "14:00"); snprintf(s.seat.next_to, 6, "15:00");
    ui_refresh(&s); pump(50);
    CHECK(find(scr, T(S_SEAT_TAKEN)) && find(scr, "09:00 - 12:30") && find(scr, "Next: 14:00 - 15:00"), "taken: its time and the next booking");
    lv_obj_update_layout(scr);
    lv_obj_t *qr = find_qr(scr);
    if (qr) {
        lv_area_t a;
        lv_obj_get_coords(qr, &a);
        CHECK(a.x1 >= 0 && a.x2 <= 170 && a.y2 <= 320, "the code fits on the 170 x 320 glass");
    } else CHECK(false, "the code is shown");
}


// #4761 -- the kiosk on the same glass: a level not read shows no place, never "Free"; read, each place in its tile, Free
// or Taken with its time and the next booking; a tile opens its card with the place's space code; a place gone from the
// level closes its card.
static void kiosk_wall(void) {
    s_lang = "kiosk";
    strings_set_lang("en");
    lv_obj_t *scr = lv_obj_create(NULL);
    lv_scr_load(scr);
    ui_build_kiosk();
    static shared_t s;
    memset(&s, 0, sizeof s);
    s.link = LINK_SELLING;
    s.kiosk_stale_min = -1;
    ui_refresh(&s); pump(50);
    CHECK(!find(scr, T(S_SEAT_FREE)) && !find_prefix(scr, T(S_SEAT_TAKEN)), "a level not read shows no place, never Free");
    s.has_kiosk = true;
    snprintf(s.kiosk.level, sizeof s.kiosk.level, "Ground");
    snprintf(s.kiosk.ws, sizeof s.kiosk.ws, "22222222-2222-4222-8222-222222222222");
    s.kiosk.n = 2;
    snprintf(s.kiosk.places[0].name, sizeof s.kiosk.places[0].name, "Meeting room");
    snprintf(s.kiosk.places[0].kind, sizeof s.kiosk.places[0].kind, "office");
    snprintf(s.kiosk.places[0].id, sizeof s.kiosk.places[0].id, "33333333-3333-4333-8333-333333333333");
    s.kiosk.places[0].has_next = true;
    snprintf(s.kiosk.places[0].next_from, 6, "14:00"); snprintf(s.kiosk.places[0].next_to, 6, "15:00");
    snprintf(s.kiosk.places[1].name, sizeof s.kiosk.places[1].name, "Window seat");
    snprintf(s.kiosk.places[1].kind, sizeof s.kiosk.places[1].kind, "seat");
    snprintf(s.kiosk.places[1].id, sizeof s.kiosk.places[1].id, "11111111-1111-4111-8111-111111111111");
    s.kiosk.places[1].taken = true;
    snprintf(s.kiosk.places[1].now_from, 6, "09:00"); snprintf(s.kiosk.places[1].now_to, 6, "12:30");
    ui_refresh(&s); pump(50);
    CHECK(find(scr, "Ground") && find(scr, T(S_KIOSK_TAP)), "the level's name, and what to do");
    CHECK(find(scr, "Meeting room") && find(scr, T(S_SEAT_FREE)) && find(scr, "Next: 14:00 - 15:00"), "a free room with its next booking");
    CHECK(find(scr, "Window seat") && find_prefix(scr, T(S_SEAT_TAKEN)) && find(scr, T(S_SEAT_NO_NEXT)), "a taken seat, nothing else today");
    CHECK(!find(scr, T(S_KIOSK_MORE)), "nothing more on the level");
    ui_kiosk_open(1); pump(50);
    CHECK(!strcmp(ui_kiosk_code(), "deskilo://space?ws=22222222-2222-4222-8222-222222222222&kind=seat&id=11111111-1111-4111-8111-111111111111"),
          "its card shows the place's space code, as the printed labels carry it");
    CHECK(find_qr(scr) != NULL && find(scr, T(S_SEAT_SCAN)), "the code is shown, with what to do with it");
    s.kiosk.n = 1;   // the seat is gone from the level
    s.kiosk.more = true;
    ui_refresh(&s); pump(50);
    CHECK(ui_kiosk_code()[0] == 0, "a place gone from the level closes its card");
    CHECK(find(scr, T(S_KIOSK_MORE)), "more places than the board shows: it says so");
    s.has_kiosk = false;
    ui_refresh(&s); pump(50);
    CHECK(!find(scr, "Meeting room"), "a level no longer read shows no place");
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
    const char *langs[] = {"en", "de", "fr", "es", "it"};
    for (int i = 0; i < 5; i++) one_language(langs[i]);
    reset_guard();
    calibration();
    pairing();
    portrait_pairing();
    large_glass_till();
    price_tag();
    seat_display();
    kiosk_wall();
    printf("%d passed, %d failed\n", passed, failed);
    return failed ? 1 : 0;
}
