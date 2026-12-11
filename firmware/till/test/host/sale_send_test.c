// SPDX-License-Identifier: AGPL-3.0-or-later
// #4519 host tests of a draft sent under the cashier's lease (main/sale_send.c):
//   lease_ended   -- the lease ended: once taken again, the same basket is sent once more and taken
//   till_refused  -- a refusal while the lease holds is the till's: sent once, not again
//   kept          -- the lease ended and the second draft is refused too: the board still holds the basket last confirmed
// Run: ./run.sh (exit 0 = all passed).
#include <stdio.h>
#include <string.h>
#include "sale_send.h"

static int failed, passed;
#define CHECK(cond, what) do { if (cond) passed++; else { failed++; printf("FAIL %s:%d %s\n", __FILE__, __LINE__, what); } } while (0)

static product_t coffee = {"item-coffee", "Coffee", 250}, croissant = {"item-croissant", "Croissant", 180};

typedef struct {
    bool answers[2];   // what the server answers to the first and the second draft
    bool held;         // whether the lease held when asked
    int drafts, asked;
    basket_t sent[2];
} fake_t;

static bool draft(const basket_t *sent, void *ctx) {
    fake_t *f = ctx;
    int i = f->drafts++;
    if (i < 2) f->sent[i] = *sent;
    return i < 2 && f->answers[i];
}
static bool lease_held(void *ctx) { fake_t *f = ctx; f->asked++; return f->held; }

static basket_t two_items(void) {
    basket_t b = {0};
    basket_add(&b, &coffee, 2);
    basket_add(&b, &croissant, 1);
    return b;
}

static void lease_ended(void) {
    basket_t b = two_items();
    fake_t f = {.answers = {false, true}, .held = false};
    CHECK(sale_send(&b, &(sale_send_t){draft, lease_held, &f}), "taken once the lease is taken again");
    CHECK(f.drafts == 2 && f.asked == 1, "sent twice, the lease asked once");
    CHECK(!memcmp(&f.sent[0], &f.sent[1], sizeof b) && f.sent[1].n == 2 && f.sent[1].items == 3,
          "the second draft is the same basket, every key in it");
}

static void till_refused(void) {
    basket_t b = two_items();
    fake_t f = {.answers = {false, true}, .held = true};
    CHECK(!sale_send(&b, &(sale_send_t){draft, lease_held, &f}), "the till's refusal stands");
    CHECK(f.drafts == 1, "and the basket is not sent again");
}

static void kept(void) {
    basket_t local = two_items(), last;
    basket_confirm(&local, local.seq);
    last = local;
    basket_add(&local, &coffee, 1);   // a key pressed after the last confirmed draft
    basket_t sent = local;
    fake_t f = {.answers = {false, false}, .held = false};
    CHECK(!sale_send(&sent, &(sale_send_t){draft, lease_held, &f}) && f.drafts == 2, "refused twice");
    basket_restore(&local, &last);   // what the board does with a refused draft (main.c)
    CHECK(local.n == 2 && local.items == 3 && local.total_minor == 680, "the basket last confirmed is still there, not emptied");
}

int main(void) {
    lease_ended();
    till_refused();
    kept();
    printf("sale_send: %d passed, %d failed\n", passed, failed);
    return failed ? 1 : 0;
}
