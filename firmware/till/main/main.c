// SPDX-License-Identifier: AGPL-3.0-or-later
// #4453/#4456 bring-up -- the till terminal. One firmware, two roles (set in the board's settings):
//   till: the company's products as keys; a tap adds the product to the basket and Deskilo prices the draft;
//   roll: the receipt roll of the open draft -- the products chosen, their prices and the total -- read from Deskilo.
// The settings screen (gear) shows what the board keeps: Wi-Fi, server, user, company and role. Written with tools/till_provision.py.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "board.h"
#include "cfg.h"
#include "esp_ota_ops.h"
#include "ota_update.h"
#include "prov.h"
#include "prov_pop.h"
#include "esp_log.h"
#include "esp_system.h"
#include "esp_timer.h"
#include "esp_app_desc.h"
#include "freertos/FreeRTOS.h"
#include "freertos/queue.h"
#include "freertos/semphr.h"
#include "freertos/task.h"
#include "lvgl.h"
#include "net.h"
#include "usb_link_hello.h"
#include "usb_link_net.h"
#include "ui.h"
#include "readable_code.h"
#include "device.h"
#include "boot_button.h"
#include "money_text.h"
#include "pending.h"
#include "pending_report.h"
#include "trace.h"
#include "strings.h"
#include "basket.h"
#include "sale_send.h"
#include "session_run.h"
#include "enroll.h"
#include "serial_code.h"
#include "esp_random.h"


static const char *TAG = "till";
#define BUF_LINES 32   // one partial buffer: 480 x 32 x 2 bytes = 30 KiB (two buffers, 60 KiB of the 520 KB SRAM)

static lv_disp_draw_buf_t s_draw;
static lv_disp_drv_t s_disp;
static lv_indev_drv_t s_indev;

// ---- state shared between the network task and the screen (guarded by s_lock; the screen copies it) ----
static shared_t S;
static SemaphoreHandle_t s_lock;
static session_form_t s_form;   // #4457 -- the till drawer's form, handed to the network task
static QueueHandle_t s_cmd;
typedef struct { int kind; int index; int64_t value; } cmd_t;
// #4508 -- the basket the screen shows at once (guarded by s_lock): the screen adds a key to it, the network task sends it
// and confirms it with the server's answer; s_last is the basket as the server last confirmed it.
static basket_t s_local, s_last;
static uint32_t s_seen;   // the state's version the screen shows

static void with_lock(void (*fn)(void *), void *arg) { xSemaphoreTake(s_lock, portMAX_DELAY); fn(arg); S.version++; xSemaphoreGive(s_lock); }
static void set_status_fn(void *a) { snprintf(S.status, sizeof S.status, "%s", (const char *)a); }
// A failure is traced and, once Deskilo is reachable, reported to it -- at most one report per kind every ten minutes,
// inside the installation's hourly budget (trace.reports_per_hour).
static void fail(const char *kind, const char *why) {
    static struct { char kind[24]; int64_t at; } sent[6];
    trace("%s: %s", kind, why);
    int64_t now = esp_timer_get_time(), free_slot = -1;
    for (int i = 0; i < 6; i++) {
        if (!strcmp(sent[i].kind, kind)) { if (now - sent[i].at < 600LL * 1000000) return; sent[i].at = now; free_slot = -2; break; }
        if (!sent[i].kind[0] && free_slot == -1) free_slot = i;
    }
    if (free_slot >= 0) { snprintf(sent[free_slot].kind, sizeof sent[free_slot].kind, "%s", kind); sent[free_slot].at = now; }
    char type[48];
    snprintf(type, sizeof type, "till.%s", kind);
    api_report(g_cfg.role, type, api_last_code());
}
static void set_status(const char *t) { with_lock(set_status_fn, (void *)t); }

// ---- the network task ----
static void roll_set_fn(void *a) { S.roll = *(roll_t *)a; S.has_roll = S.roll.n > 0; }
static void products_set_fn(void *a) { S.n_products = 0; }
// #4589 -- the published layout the board draws (guarded by s_lock): read with the products, copied by the screen when
// S.layout_rev moves
static board_layout_t s_layout;
static board_layout_t s_layout_read;   // the network task's, before it is taken under the lock
// #4452 -- the digest of the catalogue the board sells from, and one read during a sale, kept for the next customer
static char s_digest[PROFILE_DIGEST];
static product_t s_staged[MAX_PRODUCTS];
static int s_staged_n = -1;   // -1: nothing kept
static board_layout_t s_layout_staged;
static void follow_orientation(void);   // #4600, below: a board held the other way restarts turned
static char s_staged_digest[PROFILE_DIGEST];

// What the screen shows of the basket, from s_local (under s_lock).
static void show_basket(void) {
    S.shown_items = s_local.items;
    S.shown_total = s_local.total_minor;
    S.unconfirmed = !basket_is_confirmed(&s_local);
    S.version++;
}

static void set_phase(int phase, const char *status) {
    xSemaphoreTake(s_lock, portMAX_DELAY);
    S.phase = phase;
    if (status) snprintf(S.status, sizeof S.status, "%s", status);
    S.version++;
    xSemaphoreGive(s_lock);
}

// #4455 -- whether the server has yet to hear the payment the board keeps (or that it keeps none): pending_report.h
static pending_report_t s_report = {.due = true};
static int save_attempt(const void *a) {
    if (pending_save((const pending_t *)a) != ESP_OK) return 1;
    pending_report_changed(&s_report);
    return 0;
}

// #4457 -- the till's session as the screen shows it
static void publish_session(const session_t *v) {
    xSemaphoreTake(s_lock, portMAX_DELAY); S.sess = *v; S.sess_on = true; S.version++; xSemaphoreGive(s_lock);
}

// Sends the attempt under the cashier's lease. A lease that ended sends nothing: the attempt stays kept, and is sent again,
// the SAME request, once a cashier took the board again (#4519).
static pay_result_t send_attempt(const void *a, char *number, int ncap, char *why, int cap) {
    return api_finalize_cash((const pending_t *)a, number, ncap, why, cap);
}

// #4455 -- the kept payment told to the server when it changed: one try now and then, never more (pending_report.h)
static bool pending_here(const pending_t *p);
static void report_pending(void) {
    if (!pending_report_tick(&s_report)) return;
    pending_t p;
    bool kept = pending_load(&p);
    if (kept && !pending_here(&p)) { pending_report_done(&s_report, true, false); return; }
    pending_report_done(&s_report, false,
                        api_report_pending(kept ? p.request_id : NULL, kept ? p.receipt_id : NULL, kept ? p.total_minor : 0, kept ? p.currency : NULL));
}

// ---- #4519: the board's link with the server: connected by the owner's code, approved, asking for a cashier, selling ----
static link_t s_link = LINK_ENROLL;

static void set_link_fn(void *a) {
    S.link = *(const int *)a;
    device_t d;
    if (device_identity(&d) == ESP_OK) snprintf(S.fingerprint, sizeof S.fingerprint, "%s", d.fingerprint);
    const char *say = S.link == LINK_ENROLL ? (BOARD_HAS_TOUCH ? T(S_ST_CONNECT) : T(S_ST_CONNECT_SELF))
                    : S.link == LINK_PENDING ? T(S_ST_APPROVE)
                    : S.link == LINK_ASKING ? T(S_ST_ASK) : T(S_ST_CHOOSE);
    snprintf(S.status, sizeof S.status, say, S.fingerprint);
}
static void set_link(link_t l) {
    int v = (int)l;
    s_link = l;
    with_lock(set_link_fn, &v);
    trace("link: %d", v);
#if CONFIG_DESKILO_NET_USB_LINK
    usb_link_state(ulh_link_name(l));   // the app reads where the board stands in its hello
#endif
}

// #4734 -- a board without a keypad: the one-time value its QR shows, drawn each time it shows its QR and every few
// minutes while it does, and empty while the QR is not on screen (new_offer_nonce, end_offer_nonce): a code is claimed
// only for the QR the board shows now. Written by the screen's task and read by the network's, always under s_lock.
static char s_offer_nonce[33];
static bool s_auto;
// [out] (33): a copy of the value the QR shows now, or "" when none is shown
static void offer_nonce_copy(char *out) {
    xSemaphoreTake(s_lock, portMAX_DELAY);
    snprintf(out, 33, "%s", s_offer_nonce);
    xSemaphoreGive(s_lock);
}

// #4734/#4761 -- the app chose another use for a board whose use it chooses: it starts again, on a board with a keypad
// with its kept use cleared, so the next start asks the server which one (cfg_chosen_use).
static void another_use(void) {
    if (BOARD_HAS_TOUCH) cfg_set_chosen_use("");
    trace("the app chose another use: starting again");
    esp_restart();
}

// Until the board sells: its status with the server; the owner's code typed and claimed; the owner's approval waited for;
// a cashier asked for and waited for. The basket and a kept payment stay as they are meanwhile.
static void link_until_selling(void) {
    char status[24], reason[32], why[96];
    bool asked = false;
    for (;;) {
        if (s_link == LINK_ENROLL || s_link == LINK_PENDING) {
            reason[0] = 0;
            bool answered = api_status(status, sizeof status, reason, sizeof reason);
            if (answered || (reason[0] && strcmp(reason, "uncertain") != 0)) ota_server_answered();   // #4460: a refusal answers too
            if (answered) {
                link_t l = link_of_status(status);
                if (l != s_link || l != LINK_PENDING) set_link(l);
            } else if (!strcmp(reason, "uncertain")) { vTaskDelay(pdMS_TO_TICKS(3000)); continue; }
            else if (s_link != LINK_ENROLL) set_link(LINK_ENROLL);
        }
        if (s_link == LINK_ENROLL) {
            // #4466 -- the code the app handed over the setup link is presented by the board itself: three tries, then it
            // is forgotten (a new one comes from scanning the board again)
            static int setup_tries;
            char kept[ENROLL_CODE_LEN + 1];
            if (setup_tries < 3 && cfg_setup_code(kept, sizeof kept)) {
                setup_tries++;
                bool took = api_claim(kept, status, sizeof status, why, sizeof why);
                if (took || setup_tries >= 3) cfg_forget_setup_code();
                memset(kept, 0, sizeof kept);
                if (took) { trace("the setup's connection code taken: %s", status); set_link(link_of_status(status)); continue; }
                trace("the setup's connection code refused: %s", why);
            }
            cmd_t c;
            if (xQueueReceive(s_cmd, &c, pdMS_TO_TICKS(5000)) != pdTRUE || c.kind != CMD_CODE) {
                // #4734 -- a board without a keypad asks, every five seconds, for the code given for the QR it shows
                char nonce[33];
                offer_nonce_copy(nonce);
                if ((!BOARD_HAS_TOUCH || !strcmp(g_cfg.role, "auto")) && nonce[0]   // #4761: any board whose use the app chooses
                    && api_offer(nonce, status, sizeof status, why, sizeof why)
                    && strcmp(status, "none") != 0) {
                    trace("connected from the app: %s", status);
                    set_link(link_of_status(status));
                }
                continue;
            }
            // #4457 -- a board that keeps its till's session (open, or a change unsent) is not connected elsewhere
            till_guard_why_t held = session_run_setup_guard();
            if (held == TG_SESSION_OPEN || held == TG_SESSION_CHANGE || held == TG_UNSENT) {
                set_status(session_run_guard_words(held));
                trace("connection code not sent: the till's session is kept (%d)", (int)held);
                continue;
            }
            char code[ENROLL_CODE_LEN + 1];
            enroll_code_unpack(c.value, code);
            set_status(T(S_ST_SENDING));
            if (api_claim(code, status, sizeof status, why, sizeof why)) { trace("connection code taken: %s", status); set_link(link_of_status(status)); }
            else if (claim_refusal_of(why) == CLAIM_PENDING_PAYMENT) { set_status(T(S_ST_CODE_PENDING)); trace("connection code refused: %s", why); }
            else { char t[96]; snprintf(t, sizeof t, T(S_ST_CODE_REFUSED), why); set_status(t); trace("connection code refused: %s", why); }
            continue;
        }
        if (s_link == LINK_PENDING) { vTaskDelay(pdMS_TO_TICKS(3000)); continue; }
        // #4472 -- a price tag is connected once approved: it asks for no cashier
        if (s_link == LINK_ASKING && (!strcmp(g_cfg.role, "tag") || !strcmp(g_cfg.role, "seat") || !strcmp(g_cfg.role, "kiosk")
                                      || !strcmp(g_cfg.role, "auto"))) {
            set_link(LINK_SELLING);
            return;
        }
        if (s_link == LINK_ASKING) {
            if (!asked) {
                reason[0] = 0;
                if (!api_ask_cashier(reason, sizeof reason)) {
                    if (s_auto && !strncmp(reason, "purpose_", 8)) another_use();
                    link_t l = link_on(LINK_ASKING, reason);
                    if (l != LINK_ASKING) set_link(l);
                    vTaskDelay(pdMS_TO_TICKS(3000));
                    continue;
                }
                asked = true;
                trace("a cashier asked for");
            }
            reason[0] = 0;
            if (api_leased(reason, sizeof reason)) { set_link(LINK_SELLING); trace("a cashier took the board"); return; }
            if (s_auto && !strncmp(reason, "purpose_", 8)) another_use();
            link_t l = link_on(LINK_ASKING, reason);
            if (l != LINK_ASKING) { asked = false; set_link(l); continue; }
            if (strcmp(reason, "operator_pending") != 0 && strcmp(reason, "uncertain") != 0) asked = false;   // the request ended: ask again
            vTaskDelay(pdMS_TO_TICKS(3000));
            continue;
        }
        return;
    }
}

// #4734 -- a board without a keypad shows what its owner chose it for in the app: a price tag or a seat display. Until a
// use is chosen it says so and asks again; once one is named, the screen follows (S.show) and so does this start's role.
// #4761 -- a kiosk too; and a board with a keypad set up so is also a till when the app says so: one image, its use
// chosen in the app.
static void use_chosen_in_app(void) {
    s_auto = true;
    char status[24], reason[32];
    for (;;) {
        reason[0] = 0;
        if (api_status(status, sizeof status, reason, sizeof reason)) {
            const char *p = api_purpose();
            const char *show = !strcmp(p, "price_tag") ? "tag" : !strcmp(p, "seat_display") ? "seat"
                             : !strcmp(p, "kiosk") ? "kiosk" : (BOARD_HAS_TOUCH && !strcmp(p, "till")) ? "till" : "";
            if (show[0] && BOARD_HAS_TOUCH) {
                // #4761 -- a board with a keypad starts again on the use's own screen, built whole at its start
                if (cfg_set_chosen_use(show) != ESP_OK) trace("the use chosen in the app could not be kept");
                trace("the app chose: %s, starting on it", show);
                esp_restart();
            }
            if (show[0]) {
                snprintf(g_cfg.role, sizeof g_cfg.role, "%s", show);   // this start only: the setting stays "auto"
                xSemaphoreTake(s_lock, portMAX_DELAY);
                snprintf(S.show, sizeof S.show, "%s", show);
                S.version++;
                xSemaphoreGive(s_lock);
                trace("the app chose: %s", show);
#if CONFIG_DESKILO_NET_USB_LINK
                usb_link_ready(show, g_cfg.rev);   // its screen follows at the next refresh: its use is said ready
#endif
                return;
            }
            set_status(T(S_ST_CHOOSE_USE));
        } else if (!strcmp(reason, "device_revoked") || !strcmp(reason, "pair_proof_invalid")) {
            set_link(LINK_ENROLL);
            link_until_selling();
            continue;
        }
        vTaskDelay(pdMS_TO_TICKS(5000));
    }
}

static bool pending_here(const pending_t *p);

// After a call under the lease: a lease that ended asks for a cashier again, and the board waits, basket kept.
static bool lease_still_held(void) {
    const char *r = api_take_link_reason();
    if (!r[0]) return true;
    link_t l = link_on(LINK_SELLING, r);
    if (l == LINK_SELLING) return true;
    set_status(T(S_ST_LEASE_ENDED));
    set_link(l);
    link_until_selling();
    // the board may now serve another business: a payment kept from before is checked against it again
    pending_t p;
    if (pending_load(&p) && !pending_here(&p)) {
        trace("a payment of another business is pending (%.8s): nothing is sold here", p.request_id);
        set_phase(PH_BLOCKED, T(S_ST_PENDING_OTHER));
    }
    return false;
}

// #4519 -- the draft and the lease as sale_send (sale_send.h) calls them: the same basket again once a lease is taken again.
typedef struct { roll_t *roll; char *why; int why_cap; } draft_ctx_t;
static bool draft_of(const basket_t *sent, void *ctx) {
    draft_ctx_t *c = ctx;
    return api_draft(sent->lines, sent->n, c->roll, c->why, c->why_cap);
}
static bool lease_held_of(void *ctx) { return lease_still_held(); }

// What an answer does to the sale: only a proven one moves it on; anything else keeps it uncertain and the next customer waits.
static void conclude(const pending_t *p, pay_result_t r, const char *number, const char *why) {
    if (r == PAY_DONE) {
        paid_t paid = {.total_minor = p->total_minor, .given_minor = p->given_minor};
        snprintf(paid.number, sizeof paid.number, "%s", number);
        snprintf(paid.currency, sizeof paid.currency, "%s", p->currency);
        if (pending_settle(&paid) != ESP_OK) trace("paid %s, but the answer is not kept yet", number);   // a replay finds it again
        pending_report_changed(&s_report);
        char ch[40], st[120];
        money(ch, sizeof ch, p->given_minor - p->total_minor, p->currency);
        snprintf(st, sizeof st, T(S_ST_PAID), number, ch);
        trace("paid %s: %lld, given %lld", number, (long long)p->total_minor, (long long)p->given_minor);
        xSemaphoreTake(s_lock, portMAX_DELAY);
        snprintf(S.paid_number, sizeof S.paid_number, "%s", number);
        S.given = p->given_minor;
        S.due = p->total_minor;
        xSemaphoreGive(s_lock);
        set_phase(PH_PAID, st);
    } else if (r == PAY_REFUSED) {
        pending_drop();
        pending_report_changed(&s_report);
        fail("pay", why);
        char st[120];
        snprintf(st, sizeof st, T(S_ST_NOT_PAID), why);
        set_phase(PH_SELL, st);
    } else if (r == PAY_NOT_STARTED) {
        trace("payment not started: %s", why);
        set_phase(PH_SELL, T(S_ST_NOT_STARTED));
    } else {
        trace("payment result unknown: %s (request %.8s)", why, p->request_id);
        set_phase(PH_UNCERTAIN, T(S_ST_UNKNOWN));
    }
}

// Whether a kept attempt was made in the business and on the server the board serves now. One of another binding is
// never sent here (the board was connected again elsewhere): it waits, blocked, for the business it belongs to.
static bool pending_here(const pending_t *p) { return !strcmp(p->workspace, g_cfg.workspace) && !strcmp(p->server, g_cfg.url); }

// Asks Deskilo again about the attempt kept in flash: the same request, the same payload, in its own binding only.
static void settle(const pending_t *p) {
    if (!pending_here(p)) {
        trace("a payment of another business is pending (%.8s): nothing is sold here", p->request_id);
        set_phase(PH_BLOCKED, T(S_ST_PENDING_OTHER));
        return;
    }
    char number[32] = "", why[96] = "";
    pay_result_t r = send_attempt(p, number, sizeof number, why, sizeof why);
    conclude(p, r, number, why);
}

// #4472 -- a price tag: its one item read again every 30 seconds (or at once on BOOT's refresh). A read that fails keeps
// the last item on the screen and says since when; a removed or unknown board connects again.
#define TAG_EVERY_MS 30000
static void tag_loop(void) {
    tag_item_t t;
    char why[32];
    int64_t last_ok = esp_timer_get_time();
    for (;;) {
        why[0] = 0;
        int got = api_tag(&t, why, sizeof why);
        if (got >= 0) last_ok = esp_timer_get_time();
        int stale = (int)((esp_timer_get_time() - last_ok) / 60000000);
        xSemaphoreTake(s_lock, portMAX_DELAY);
        if (got == 1) { S.tag = t; S.has_tag = true; S.tag_stale_min = -1; S.status[0] = 0; }
        else if (got == 0) { S.has_tag = false; S.tag_stale_min = -1; snprintf(S.status, sizeof S.status, "%s", T(S_ST_TAG_NONE)); }
        else if (got == 2) { S.has_tag = false; S.tag_stale_min = -1; snprintf(S.status, sizeof S.status, "%s", T(S_ST_TAG_GONE)); }   // #4472
        else if (!strcmp(why, "purpose_till")) { S.has_tag = false; snprintf(S.status, sizeof S.status, "%s", T(S_ST_TAG_TILL)); }
        else if (S.has_tag) { S.tag_stale_min = stale; snprintf(S.status, sizeof S.status, T(S_ST_TAG_STALE), stale); }
        else snprintf(S.status, sizeof S.status, "%s", why);
        S.version++;
        xSemaphoreGive(s_lock);
        if (got < 0) fail("tag", why);
        if (s_auto && !strcmp(why, "purpose_till")) another_use();
        if (!strcmp(why, "device_revoked") || !strcmp(why, "pair_proof_invalid") || !strcmp(why, "pair_pending")) {
            set_link(!strcmp(why, "pair_pending") ? LINK_PENDING : LINK_ENROLL);
            link_until_selling();
            continue;
        }
        cmd_t c;
        if (xQueueReceive(s_cmd, &c, pdMS_TO_TICKS(TAG_EVERY_MS)) == pdTRUE && c.kind == CMD_REPORT)
            set_status(api_report(g_cfg.role, "till.traces_sent", "") ? T(S_ST_TRACES_SENT) : T(S_ST_TRACES_NOT_SENT));
    }
}

// #4473 -- a seat display: its place read again every 30 seconds. A read that fails keeps what the screen showed and
// says for how long; a place never read shows no state at all, so it is never shown free unread.
#define SEAT_EVERY_MS 30000
static void seat_loop(void) {
    static seat_state_t st;
    char why[32];
    int64_t last_ok = esp_timer_get_time();
    for (;;) {
        why[0] = 0;
        int got = api_seat(&st, why, sizeof why);
        if (got >= 0) last_ok = esp_timer_get_time();
        int stale = (int)((esp_timer_get_time() - last_ok) / 60000000);
        xSemaphoreTake(s_lock, portMAX_DELAY);
        if (got == 1) { S.seat = st; S.has_seat = true; S.seat_stale_min = -1; S.status[0] = 0; }
        else if (got == 0) { S.has_seat = false; S.seat_stale_min = -1; snprintf(S.status, sizeof S.status, "%s", T(S_ST_SEAT_NONE)); }
        else if (!strcmp(why, "purpose_other")) { S.has_seat = false; snprintf(S.status, sizeof S.status, "%s", T(S_ST_SEAT_OTHER)); }
        else if (S.has_seat) { S.seat_stale_min = stale; snprintf(S.status, sizeof S.status, T(S_ST_TAG_STALE), stale); }
        else snprintf(S.status, sizeof S.status, "%s", why);
        S.version++;
        xSemaphoreGive(s_lock);
        if (got < 0) fail("seat", why);
        if (s_auto && !strcmp(why, "purpose_other")) another_use();
        if (!strcmp(why, "device_revoked") || !strcmp(why, "pair_proof_invalid") || !strcmp(why, "pair_pending")) {
            set_link(!strcmp(why, "pair_pending") ? LINK_PENDING : LINK_ENROLL);
            link_until_selling();
            continue;
        }
        cmd_t c;
        if (xQueueReceive(s_cmd, &c, pdMS_TO_TICKS(SEAT_EVERY_MS)) == pdTRUE && c.kind == CMD_REPORT)
            set_status(api_report(g_cfg.role, "till.traces_sent", "") ? T(S_ST_TRACES_SENT) : T(S_ST_TRACES_NOT_SENT));
    }
}

// #4761 -- a kiosk: its level read again every 30 seconds, as a seat display reads its place. A read that fails keeps
// what the screen showed and says for how long; a level never read shows no place at all, so none is shown free unread.
#define KIOSK_EVERY_MS 30000
static void kiosk_loop(void) {
    static kiosk_t k;
    char why[32];
    int64_t last_ok = esp_timer_get_time();
    for (;;) {
        why[0] = 0;
        int got = api_kiosk(&k, why, sizeof why);
        if (got >= 0) last_ok = esp_timer_get_time();
        int stale = (int)((esp_timer_get_time() - last_ok) / 60000000);
        xSemaphoreTake(s_lock, portMAX_DELAY);
        if (got == 1) { S.kiosk = k; S.has_kiosk = true; S.kiosk_stale_min = -1; S.status[0] = 0; }
        else if (got == 0) { S.has_kiosk = false; S.kiosk_stale_min = -1; snprintf(S.status, sizeof S.status, "%s", T(S_ST_KIOSK_NONE)); }
        else if (!strcmp(why, "purpose_other")) { S.has_kiosk = false; snprintf(S.status, sizeof S.status, "%s", T(S_ST_KIOSK_OTHER)); }
        else if (S.has_kiosk) { S.kiosk_stale_min = stale; snprintf(S.status, sizeof S.status, T(S_ST_TAG_STALE), stale); }
        else snprintf(S.status, sizeof S.status, "%s", why);
        S.version++;
        xSemaphoreGive(s_lock);
        if (got < 0) fail("kiosk", why);
        if (s_auto && !strcmp(why, "purpose_other")) another_use();
        if (!strcmp(why, "device_revoked") || !strcmp(why, "pair_proof_invalid") || !strcmp(why, "pair_pending")) {
            set_link(!strcmp(why, "pair_pending") ? LINK_PENDING : LINK_ENROLL);
            link_until_selling();
            continue;
        }
        cmd_t c;
        if (xQueueReceive(s_cmd, &c, pdMS_TO_TICKS(KIOSK_EVERY_MS)) == pdTRUE && c.kind == CMD_REPORT)
            set_status(api_report(g_cfg.role, "till.traces_sent", "") ? T(S_ST_TRACES_SENT) : T(S_ST_TRACES_NOT_SENT));
    }
}

// #4460 -- what holds a restart into a new image: a payment sent or kept and not settled, a basket or a payment screen the
// person is in. The drawer is never driven by this firmware (board.c), so no pulse waits.
static void ota_guard(up_guard_t *g) {
    if (strcmp(g_cfg.role, "till") != 0) return;
    pending_t p;
    bool kept = pending_load(&p);
    xSemaphoreTake(s_lock, portMAX_DELAY);
    int phase = S.phase;
    xSemaphoreGive(s_lock);
    g->payment_in_flight = phase == PH_PAYING;
    g->intent_unresolved = kept || phase == PH_UNCERTAIN || phase == PH_BLOCKED || session_run_kept();   // #4457
    g->ui_busy = phase != PH_SELL || s_local.n > 0;
    g->reconciled = !kept;
}

static void net_task(void *arg) {
    static roll_t roll;
    static product_t prods[MAX_PRODUCTS];
    char why[96] = "", seen_receipt[40] = "x";   // "x": the first answer is always traced
    int seen_revision = -1;
    trace("start: role %s, firmware %s", g_cfg.role, esp_app_get_description()->version);
#if CONFIG_DESKILO_NET_USB_LINK
    // #4906 -- no Wi-Fi: the board reaches its installation over its USB cable, through the app on the computer
    set_status(T(S_ST_USB));
    {
        device_t me;
        if (device_identity(&me) != ESP_OK || !usb_link_start(g_cfg.url, me.id, me.secret_hash, esp_app_get_description()->version)) {
            trace("USB link failed"); set_status(T(S_ST_USB)); vTaskDelete(NULL);
        }
    }
    trace("USB link up");
#else
    set_status(T(S_ST_WIFI));
    if (net_connect(g_cfg.nets, g_cfg.n_nets) != ESP_OK) { trace("Wi-Fi or time failed"); set_status("Wi-Fi or time failed: check Settings"); vTaskDelete(NULL); }
    trace("Wi-Fi up");
    ota_start(ota_guard);   // #4460: a build with a trusted key looks for updates; any other never does
#endif
    set_link(LINK_ENROLL);
    link_until_selling();
    xSemaphoreTake(s_lock, portMAX_DELAY); S.online = true; xSemaphoreGive(s_lock);
    // #4734: becomes "tag", "seat" or #4761 "kiosk"; a board with a keypad starts again on the use the app named
    if (!strcmp(g_cfg.role, "auto")) use_chosen_in_app();
    if (!strcmp(g_cfg.role, "tag")) tag_loop();   // never returns
    if (!strcmp(g_cfg.role, "seat")) seat_loop();   // never returns
    if (!strcmp(g_cfg.role, "kiosk")) kiosk_loop();   // never returns, #4761
    if (!strcmp(g_cfg.role, "till")) {
        profile_t prof;
        int n = api_products(prods, MAX_PRODUCTS, &s_layout_read, &prof, why, sizeof why);
        xSemaphoreTake(s_lock, portMAX_DELAY);
        if (n >= 0) { memcpy(S.products, prods, sizeof prods); S.n_products = n; s_layout = s_layout_read; S.layout_rev++; memcpy(s_digest, prof.digest, sizeof s_digest); }
        snprintf(S.status, sizeof S.status, "%s", n < 0 ? why : (n == 0 ? T(S_ST_NO_PRODUCTS) : T(S_ST_CHOOSE)));
        S.version++;
        xSemaphoreGive(s_lock);
        if (n < 0) fail("products", why); else { trace("%d products", n); follow_orientation(); }
        pending_t p;
        if (pending_load(&p)) {
            // a payment sent before the restart: settled first, under the binding it was made in, before anything is sold
            if (!pending_here(&p)) {
                trace("a payment of another business is pending (%.8s): nothing is sold here", p.request_id);
                set_phase(PH_BLOCKED, T(S_ST_PENDING_OTHER));
            } else {
                trace("restart with a payment pending (%.8s)", p.request_id);
                set_phase(PH_UNCERTAIN, T(S_ST_UNKNOWN));
                settle(&p);
            }
        }
        // #4457 -- the till's session: a change kept from before asked again, then the session read and shown
        static const session_run_port_t sport = {.publish = publish_session, .lease_held = lease_still_held};
        session_run_start(&sport);
    } else set_status(T(S_ST_WAITING));
    for (;;) {
        cmd_t c;
        bool got = xQueueReceive(s_cmd, &c, strcmp(g_cfg.role, "roll") == 0 ? pdMS_TO_TICKS(1500) : pdMS_TO_TICKS(1000)) == pdTRUE;
        if (!got && !strcmp(g_cfg.role, "till")) { report_pending(); session_run_tick(); }
        static int idle;
        int phase_now;
        xSemaphoreTake(s_lock, portMAX_DELAY); phase_now = S.phase; xSemaphoreGive(s_lock);
        if (phase_now == PH_UNCERTAIN && ((got && c.kind == CMD_RETRY) || (!got && ++idle >= 10))) {
            idle = 0;
            pending_t p;
            if (pending_load(&p)) { settle(&p); lease_still_held(); } else set_phase(PH_SELL, T(S_ST_CHOOSE));
            continue;
        }
        if (got && c.kind == CMD_REPORT) { set_status(api_report(g_cfg.role, "till.traces_sent", "") ? T(S_ST_TRACES_SENT) : T(S_ST_TRACES_NOT_SENT)); continue; }
        if (got && c.kind == CMD_SESSION) {   // #4457 -- a form of the till drawer's panel
            session_form_t f;
            xSemaphoreTake(s_lock, portMAX_DELAY); f = s_form; xSemaphoreGive(s_lock);
            session_run_command(&f);
            continue;
        }
        if (!strcmp(g_cfg.role, "roll")) {
            bool ok = api_roll(&roll, why, sizeof why);
            if (!ok && !lease_still_held()) continue;
            xSemaphoreTake(s_lock, portMAX_DELAY);
            bool changed = ok ? (strcmp(seen_receipt, roll.receipt_id) || seen_revision != roll.revision) : (seen_receipt[0] != 0 || why[0]);
            if (ok) { S.roll = roll; S.has_roll = true; snprintf(S.status, sizeof S.status, T(S_ST_RECEIPT), roll.receipt_id, roll.revision); }
            else { S.has_roll = false; snprintf(S.status, sizeof S.status, "%s", why[0] ? why : T(S_ST_WAITING)); }
            S.version++;
            xSemaphoreGive(s_lock);
            if (changed) {
                if (ok) trace("receipt %.8s rev %d: %d lines", roll.receipt_id, roll.revision, roll.n);
                else if (why[0]) fail("roll", why);
                else trace("no open receipt");
                snprintf(seen_receipt, sizeof seen_receipt, "%s", ok ? roll.receipt_id : "");
                seen_revision = ok ? roll.revision : 0;
            }
            continue;
        }
        if (!got) continue;
        if (c.kind == CMD_NEXT && (phase_now == PH_UNCERTAIN || phase_now == PH_PAYING || phase_now == PH_BLOCKED)) {
            set_status(phase_now == PH_BLOCKED ? T(S_ST_PENDING_OTHER) : T(S_ST_SETTLE_FIRST));
            continue;
        }
        if (c.kind == CMD_PAY) {
            if (phase_now != PH_SELL) continue;
            int64_t due = api_draft_total();
            xSemaphoreTake(s_lock, portMAX_DELAY);
            bool payable = S.has_roll && S.roll.revision > 0 && due > 0 && due == S.roll.total_minor && basket_is_confirmed(&s_local);
            if (payable) { S.due = due; S.phase = PH_CASH; S.version++; }
            xSemaphoreGive(s_lock);
            if (!payable) set_status(T(S_ST_NOTHING_TO_PAY));
            continue;
        }
        if (c.kind == CMD_CASH) {
            if (phase_now != PH_CASH) continue;
            if (c.index == 0) { set_phase(PH_SELL, T(S_ST_CANCELLED)); continue; }
            pending_t p = {0};
            xSemaphoreTake(s_lock, portMAX_DELAY);
            p.total_minor = S.due;
            p.given_minor = c.value;
            snprintf(p.receipt_id, sizeof p.receipt_id, "%.36s", S.roll.receipt_id);
            p.revision = S.roll.revision;
            snprintf(p.currency, sizeof p.currency, "%s", S.roll.currency);
            xSemaphoreGive(s_lock);
            // the server's total, unchanged since it was shown, and enough cash: else nothing is sent
            int64_t change;
            if (!pay_cash_enough(p.total_minor, p.given_minor, &change) || api_draft_total() != p.total_minor) { set_phase(PH_CASH, T(S_ST_NOT_ENOUGH)); continue; }
            api_new_id(p.request_id);
            snprintf(p.workspace, sizeof p.workspace, "%.36s", g_cfg.workspace);
            snprintf(p.server, sizeof p.server, "%.95s", g_cfg.url);
            trace("paying %.8s rev %d: %lld cash, given %lld (request %.8s)", p.receipt_id, p.revision, (long long)p.total_minor, (long long)p.given_minor, p.request_id);
            set_phase(PH_PAYING, T(S_ST_PAYING));
            char number[32] = "", pwhy[96] = "";
            pay_result_t r = pay_run(&p, save_attempt, send_attempt, number, sizeof number, pwhy, sizeof pwhy);   // kept first, then sent
            conclude(&p, r, number, pwhy);
            lease_still_held();
            continue;
        }
        if (c.kind == CMD_RETRY) continue;
        if (c.kind == CMD_REFRESH) {   // the products read again: added ones appear without a restart
            session_run_command(&(session_form_t){.cmd = SC_RELOAD});   // #4457: and the till's session
            profile_t prof;
            int n = api_products(prods, MAX_PRODUCTS, &s_layout_read, &prof, why, sizeof why);
            xSemaphoreTake(s_lock, portMAX_DELAY);
            // #4452 -- a catalogue the board does not speak never replaces the one it sells from; a new one read during a
            // sale is kept for the next customer, so the basket and the keys never change under the cashier's hands
            profile_step_t step = n < 0 ? PROFILE_SAME : profile_step(s_digest, prof.digest, phase_now == PH_SELL && s_local.n == 0);
            if (n >= 0 && step == PROFILE_APPLY) {
                memcpy(S.products, prods, sizeof prods); S.n_products = n; s_layout = s_layout_read; S.layout_rev++;
                memcpy(s_digest, prof.digest, sizeof s_digest); s_staged_n = -1;
                snprintf(S.status, sizeof S.status, T(S_ST_UPDATED), n);
            } else if (n >= 0 && step == PROFILE_STAGE) {
                memcpy(s_staged, prods, sizeof prods); s_staged_n = n; s_layout_staged = s_layout_read;
                memcpy(s_staged_digest, prof.digest, sizeof s_staged_digest);
                snprintf(S.status, sizeof S.status, "%s", T(S_ST_STAGED));
            } else if (n >= 0) snprintf(S.status, sizeof S.status, T(S_ST_UPDATED), S.n_products);
            else snprintf(S.status, sizeof S.status, "%s", why);
            S.version++;
            xSemaphoreGive(s_lock);
            if (n < 0) fail("products", why); else trace("products read again: %d (%s)", n, step == PROFILE_SAME ? "unchanged" : step == PROFILE_STAGE ? "kept for the next customer" : "taken");
            if (n >= 0 && step == PROFILE_APPLY) follow_orientation();
            continue;
        }
        if (c.kind == CMD_NEXT) {
            xSemaphoreTake(s_lock, portMAX_DELAY); basket_clear(&s_local); s_last = s_local; show_basket(); xSemaphoreGive(s_lock);
            api_reset_draft();
            memset(&roll, 0, sizeof roll);
            xSemaphoreTake(s_lock, portMAX_DELAY); S.roll = roll; S.has_roll = false; S.phase = PH_SELL; S.paid_number[0] = 0; snprintf(S.status, sizeof S.status, T(S_ST_NEXT));
            if (s_staged_n >= 0) {   // #4452: the catalogue read during the sale, taken now that it is over
                memcpy(S.products, s_staged, sizeof s_staged); S.n_products = s_staged_n; s_layout = s_layout_staged; S.layout_rev++;
                memcpy(s_digest, s_staged_digest, sizeof s_digest); s_staged_n = -1;
                trace("next customer: the catalogue read during the sale taken");
            }
            S.version++; xSemaphoreGive(s_lock);
            trace("next customer");
            follow_orientation();
            continue;
        }
        if (phase_now != PH_SELL) continue;   // the basket is frozen from the cash count on
        // #4508 -- the screen added the key already; the basket as it stands now goes to the server, once: keys pressed
        // while an earlier draft was on its way are in it, and their own commands then find it confirmed
        basket_t sent;
        xSemaphoreTake(s_lock, portMAX_DELAY); sent = s_local; xSemaphoreGive(s_lock);
        if (basket_is_confirmed(&sent)) continue;
        set_status(T(S_ST_SENDING));
        const int64_t t0 = esp_timer_get_time();
        draft_ctx_t dc = {.roll = &roll, .why = why, .why_cap = sizeof why};
        bool ok = sale_send(&sent, &(sale_send_t){.draft = draft_of, .lease_held = lease_held_of, .ctx = &dc});
        xSemaphoreTake(s_lock, portMAX_DELAY);
        if (ok) {
            S.roll = roll; S.has_roll = true; basket_confirm(&s_local, sent.seq); s_last = sent; s_last.confirmed = sent.seq;
            snprintf(S.status, sizeof S.status, "%s", basket_is_confirmed(&s_local) ? T(S_ST_CHOOSE) : T(S_ST_SENDING));
        } else { basket_restore(&s_local, &s_last); snprintf(S.status, sizeof S.status, "%s", why); }
        show_basket();
        xSemaphoreGive(s_lock);
        if (ok) trace("draft of %d items: receipt %.8s rev %d in %lld ms", sent.items, roll.receipt_id, roll.revision,
                      (long long)((esp_timer_get_time() - t0) / 1000));
        else fail("draft", why);
    }
}

// ---- the display and touch glue; the screens themselves are ui.c ----
static void flush(lv_disp_drv_t *drv, const lv_area_t *a, lv_color_t *px) {
    // done when the transfer ends (drawn, below); a draw refused (the bus busy past its bound) drops this frame's area
    if (board_draw(a->x1, a->y1, a->x2 + 1, a->y2 + 1, px) != ESP_OK) lv_disp_flush_ready(drv);
}
static void read_touch(lv_indev_drv_t *drv, lv_indev_data_t *d) {
    int x, y;
    if (board_touch(&x, &y)) { d->state = LV_INDEV_STATE_PR; d->point.x = x; d->point.y = y; }
    else d->state = LV_INDEV_STATE_REL;
}
static void tick(void *arg) { lv_tick_inc(2); }
// #4508 -- a buffer is drawn into again only once its pixels reached the panel, not as soon as they were queued
static void drawn(void *ctx) { lv_disp_flush_ready((lv_disp_drv_t *)ctx); }


// #4457 -- the session as the screen shows it (the form itself is declared with the shared state above)
static void ui_session(const session_form_t *f) {
    xSemaphoreTake(s_lock, portMAX_DELAY); s_form = *f; xSemaphoreGive(s_lock);
    cmd_t c = {CMD_SESSION, 0, 0};
    xQueueSend(s_cmd, &c, 0);
}

static void ui_send(int kind, int index, int64_t value) {
    // #4508 -- a key is on the screen at once: its line and the total from the price the board holds; the server confirms
    if (kind == CMD_TAP) {
        static shared_t copy;
        bool added = false;
        xSemaphoreTake(s_lock, portMAX_DELAY);
        if (S.phase == PH_SELL && index >= 0 && index < S.n_products) {
            added = basket_add(&s_local, &S.products[index], value > 0 && value < 1000 ? (int)value : 1);
            if (added) show_basket();
        }
        copy = S;
        xSemaphoreGive(s_lock);
        if (!added) return;
        s_seen = copy.version;
        ui_refresh(&copy);
    }
    cmd_t c = {kind, index, value};
    xQueueSend(s_cmd, &c, 0);
}
// #4455 terminal_pending_record_guard -- a payment kept and not settled keeps the board's setup: erased, the board could
// no longer ask again for it under the business it was made in. Its reconciliation goes on as before.
static bool ui_reset(char *why, int cap) {
    pending_t p;
    till_guard_why_t held = session_run_setup_guard();   // #4457: the till's session too
    if (held != TG_NONE && held != TG_PAYMENT) {
        snprintf(why, cap, "%s", session_run_guard_words(held));
        trace("setup kept: the till's session is kept (%d)", (int)held);
        return false;
    }
    if (pending_load(&p)) {
        char amount[40];
        money(amount, sizeof amount, p.total_minor, p.currency);
        snprintf(why, cap, T(S_ST_RESET_PENDING), amount, p.request_id);
        trace("setup kept: payment %.8s of %s not settled", p.request_id, amount);
        return false;
    }
    cfg_erase();
    // #4466 -- a new identity at the next start: the board shows a new code, and its old enrollment is refused
    if (device_forget() != ESP_OK) trace("factory reset: the board's identity was not wiped");
    esp_restart();
    return true;
}
// #4600 -- the published layout says how the till is held: a board held the other way restarts turned (its screens are
// laid out for its width when built). Only where a new layout is taken, so never under a basket.
static bool s_tall;
static void follow_orientation(void) {
    xSemaphoreTake(s_lock, portMAX_DELAY);
    bool tall = s_layout.tall;
    xSemaphoreGive(s_lock);
    if (tall == s_tall || !BOARD_HAS_TOUCH) return;
    if (cfg_set_tall(tall) != ESP_OK) {   // never a restart that would not change anything
        trace("the orientation could not be kept: the screen stays as it is");
        s_tall = tall;
        return;
    }
    trace("the layout is held %s: the board restarts turned", tall ? "tall" : "wide");
    vTaskDelay(pdMS_TO_TICKS(300));
    esp_restart();
}
static void ui_layout(board_layout_t *out) { xSemaphoreTake(s_lock, portMAX_DELAY); *out = s_layout; xSemaphoreGive(s_lock); }
static void save_cal(const touch_cal_t *cal) {
    board_touch_set_cal(cal);
    if (touch_cal_save(cal) != ESP_OK) trace("touch calibration not kept: it holds until the next restart");
}
// Hands the screen a copy of the shared state whenever its version changed.
// ---- the pairing code (#4474): BOOT held for 3 s shows it, on every board; pressed again, it closes ----
static char s_pop[PROV_POP_LEN + 1];   // #4466: the setup link's proof while the board offers one (never traced)
static char s_pairing[PAIRING_PAYLOAD_LEN];   // the payload with its 64-character hash (device.h)
static char s_readable[READABLE_CODE_LEN];   // #4466: the code typed instead of scanning
static device_t s_device;
static boot_button_t s_boot;
// #4734 -- a board without a keypad draws a new one-time value each time it shows its QR, so a code is made only from
// the QR it shows now; a board with a keypad types its code and shows none, unless (#5124) it is set to `auto`: it then
// connects itself as a board without a keypad does (link_until_selling claims the code given for the value it shows)
#define OFFER_NONCE_MS (5 * 60 * 1000)   // a QR shown longer than this shows a new value
static int64_t s_nonce_at;
static void new_offer_nonce(void) {
    if (BOARD_HAS_TOUCH && strcmp(g_cfg.role, "auto") != 0) return;
    uint8_t b[16];
    char fresh[33];
    esp_fill_random(b, sizeof b);
    for (int i = 0; i < 16; i++) snprintf(fresh + 2 * i, 3, "%02x", b[i]);
    xSemaphoreTake(s_lock, portMAX_DELAY);
    snprintf(s_offer_nonce, sizeof s_offer_nonce, "%s", fresh);
    xSemaphoreGive(s_lock);
    s_nonce_at = esp_timer_get_time();
    device_pairing_payload(&s_device, BOARD_PROFILE, esp_app_get_description()->version, fresh, s_pop, s_pairing, sizeof s_pairing);
}
// the QR closed: its value is no longer the board's
static void end_offer_nonce(void) {
    xSemaphoreTake(s_lock, portMAX_DELAY);
    s_offer_nonce[0] = 0;
    xSemaphoreGive(s_lock);
}
// opens the QR with a new value, or closes it and ends its value
static void toggle_pairing(void) {
    if (ui_pairing_shown()) { ui_toggle_pairing(NULL, NULL, NULL); end_offer_nonce(); return; }
    new_offer_nonce();
    ui_toggle_pairing(s_pairing, s_device.fingerprint, s_readable);
}
static void boot_cb(lv_timer_t *t) {
    if (boot_button_poll(&s_boot, board_boot_button(), ui_pairing_shown())) toggle_pairing();
    // a QR on screen for long shows a new value, so a photograph of it stops being one the board accepts
    else if ((!BOARD_HAS_TOUCH || !strcmp(g_cfg.role, "auto")) && ui_pairing_shown()
             && esp_timer_get_time() - s_nonce_at > (int64_t)OFFER_NONCE_MS * 1000) {
        toggle_pairing();
        toggle_pairing();
    }
}

static void refresh_cb(lv_timer_t *t) {
    static shared_t copy;
    xSemaphoreTake(s_lock, portMAX_DELAY);
    if (S.version == s_seen) { xSemaphoreGive(s_lock); return; }
    copy = S;
    xSemaphoreGive(s_lock);
    s_seen = copy.version;
    // #4734 -- a board without a keypad: once connected its QR gives way to its state, and once the app named its use
    // that screen is built
    static char built[8];
    if (strcmp(copy.show, built) != 0) {
        snprintf(built, sizeof built, "%s", copy.show);
        if (ui_pairing_shown()) toggle_pairing();
        if (!strcmp(built, "tag")) ui_build_tag();
        else if (!strcmp(built, "seat")) ui_build_seat();
        else if (!strcmp(built, "kiosk")) ui_build_kiosk();   // #4761
    } else if (!BOARD_HAS_TOUCH && copy.link != LINK_ENROLL && ui_pairing_shown() && !strcmp(g_cfg.role, "auto")) {
        toggle_pairing();
    }
    ui_refresh(&copy);
}

void app_main(void) {
    trace_init();
    ota_boot();   // #4460: whether this image is on trial, before anything else is judged
    ESP_ERROR_CHECK(cfg_load());
    // #4761 -- a board with a keypad whose use the app chose starts as that use; the server's answer still decides
    if (BOARD_HAS_TOUCH && !strcmp(g_cfg.role, "auto")) {
        char use[8];
        cfg_chosen_use(use, sizeof use);
        if (!strcmp(use, "till") || !strcmp(use, "kiosk") || !strcmp(use, "tag") || !strcmp(use, "seat")) {
            snprintf(g_cfg.role, sizeof g_cfg.role, "%s", use);
            s_auto = true;
        }
    }
    strings_set_lang(g_cfg.lang);
    bool records = true;   // #4460: what an image on trial must read (ota_local_checks)
    if (pending_init() != ESP_OK) {
        records = false;   // the attempts area unreadable: a pending payment may be in it, so nothing is sold
        trace("the payment store cannot be read: nothing is sold until it is looked at");
        S.phase = PH_BLOCKED;
    }
    ESP_ERROR_CHECK(board_init());
    touch_cal_t cal;
    if (touch_cal_load(&cal)) board_touch_set_cal(&cal);   // the calibration taken on this board, else the vendor's range
    bool calibrate = BOARD_HAS_TOUCH && board_boot_button();   // BOOT held at start on a touch board: calibrate first
    bool identity = device_identity(&s_device) == ESP_OK;
    // #4466 -- a board not set up offers its setup link with a new proof at every start; the QR carries it
    bool offer_link = identity && !cfg_complete() && prov_available();
    if (offer_link) {
        uint8_t raw[8];
        esp_fill_random(raw, sizeof raw);
        prov_pop_make(raw, s_pop);
        memset(raw, 0, sizeof raw);
    }
    if (identity) {
        device_pairing_payload(&s_device, BOARD_PROFILE, esp_app_get_description()->version, "", s_pop, s_pairing, sizeof s_pairing);
        device_readable_code(&s_device, BOARD_PROFILE_CODE, s_readable);
        trace("device %.8s, code %s", s_device.id, s_device.fingerprint);
    } else { records = false; trace("the device identity cannot be read: the board shows no pairing code"); }
    lv_init();
    static lv_color_t buf1[BOARD_LCD_W * BUF_LINES], buf2[BOARD_LCD_W * BUF_LINES];
    lv_disp_draw_buf_init(&s_draw, buf1, buf2, BOARD_LCD_W * BUF_LINES);
    lv_disp_drv_init(&s_disp);
    s_disp.hor_res = BOARD_LCD_W;
    s_disp.ver_res = BOARD_LCD_H;
    s_disp.flush_cb = flush;
    s_disp.draw_buf = &s_draw;
    s_disp.sw_rotate = 1;   // #4600: a board held tall draws turned; LVGL turns the touches with it
    lv_disp_drv_register(&s_disp);
    s_tall = BOARD_HAS_TOUCH && cfg_tall();
    // a calibration is taken on the screen as the panel is: a board started to calibrate is not turned this time
    if (s_tall && !calibrate) lv_disp_set_rotation(NULL, LV_DISP_ROT_270);
    board_on_drawn(drawn, &s_disp);
    lv_indev_drv_init(&s_indev);
    s_indev.type = LV_INDEV_TYPE_POINTER;
    s_indev.read_cb = read_touch;
    lv_indev_drv_register(&s_indev);
    const esp_timer_create_args_t t = {.callback = tick, .name = "lv_tick"};
    esp_timer_handle_t h;
    ESP_ERROR_CHECK(esp_timer_create(&t, &h));
    ESP_ERROR_CHECK(esp_timer_start_periodic(h, 2000));
    s_lock = xSemaphoreCreateMutex();
    static const ui_port_t port = {.send = ui_send, .factory_reset = ui_reset, .raw_touch = board_touch_raw, .save_cal = save_cal, .layout = ui_layout,
                                   .session = ui_session};
    ui_init(&port);
    s_cmd = xQueueCreate(8, sizeof(cmd_t));
    // a board without touch has no till or roll screen: it is a price tag (#4472), a seat display (#4473), a kiosk (#4761)
    // or shows its code
    bool tag = !strcmp(g_cfg.role, "tag"), seat = !strcmp(g_cfg.role, "seat"), kiosk = !strcmp(g_cfg.role, "kiosk");
    // #4734 -- "auto": a board whose use is chosen in the app; #4761 a board with a keypad too (till or kiosk)
    bool chosen = !strcmp(g_cfg.role, "auto");
    if (!cfg_complete() || (!BOARD_HAS_TOUCH && !tag && !seat && !kiosk && !chosen)) {
        ui_build_not_set_up();
        toggle_pairing();   // a board not set up shows its code by itself
        if (offer_link) {
            char service[16];
            snprintf(service, sizeof service, "DESKILO-%.6s", s_device.id);
            for (char *c = service; *c; c++) if (*c >= 'a' && *c <= 'z') *c -= 32;
            if (prov_start(service, s_pop, NULL) != ESP_OK) trace("the setup link could not be opened");
        }
        trace("not set up: no settings on this board");
    } else {
        if (tag) { ui_build_tag(); serial_code_start(ui_send); }
        else if (seat) { ui_build_seat(); serial_code_start(ui_send); }
        else if (kiosk) { ui_build_kiosk(); serial_code_start(ui_send); }
        else if (chosen) {
            // it shows its QR and connects itself once its owner pressed Connect in the app (a code over USB still works)
            ui_build_not_set_up();
            toggle_pairing();   // with a new one-time value
            serial_code_start(ui_send);
        }
        else if (!strcmp(g_cfg.role, "till")) ui_build_till(); else ui_build_roll();
        lv_timer_create(refresh_cb, 200, NULL);
        xTaskCreatePinnedToCore(net_task, "net", 12288, NULL, 4, NULL, 0);
    }
    if (calibrate) ui_calibrate();
    boot_button_init(&s_boot);
    lv_timer_create(boot_cb, 100, NULL);
    board_backlight(true);
    // #4474: the screens are up, so this image works: an update that never got here is rolled back at the next start.
    // #4460: an image on trial also waits for the server's answer within bounded attempts (ota_update.h)
    ota_local_checks(records, true, s_indev.read_cb != NULL);
    ESP_LOGI(TAG, "up (%s, %s): free heap %lu", g_cfg.role[0] ? g_cfg.role : "no settings", esp_app_get_description()->version,
             (unsigned long)esp_get_free_heap_size());
#if CONFIG_DESKILO_NET_USB_LINK
    bool said_ready = false;
#endif
    for (;;) {
        lv_timer_handler();
#if CONFIG_DESKILO_NET_USB_LINK
        // the first screen of its use is on the panel now: the board's hello says it is ready, with its use and the
        // revision of its settings, so the app that installed it knows the install worked (a board not set up is not)
        if (!said_ready && cfg_complete()) usb_link_ready(g_cfg.role, g_cfg.rev);
        said_ready = true;
#endif
        vTaskDelay(pdMS_TO_TICKS(10));
    }
}
