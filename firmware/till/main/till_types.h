// SPDX-License-Identifier: AGPL-3.0-or-later
// #4453/#4456 -- the plain data the network task fills and the screen shows: no ESP-IDF in here, so the host tests use it.
#pragma once
#include <stdbool.h>
#include <stdint.h>

#include "kiosk.h"
#include "session.h"

// #4589: a published layout may name more products than the fixed screen shows (8): its keys sell up to 24
#define MAX_PRODUCTS 24
#define MAX_LINES 24

typedef struct { char id[40]; char name[40]; int price_minor; } product_t;
typedef struct { char label[48]; char qty[16]; int gross_minor; } roll_line_t;
typedef struct {
    roll_line_t lines[MAX_LINES];
    int n;
    int total_minor;
    char currency[4];
    int revision;
    char receipt_id[40];
} roll_t;
typedef struct { char item_id[40]; int qty; } basket_line_t;

// The commands the screen sends to the network task.
// #4519 CMD_CODE: the connection code typed, its symbols packed in the value (enroll.h)
// #4457 CMD_SESSION: a form of the till drawer's panel (session.h), handed over beside the command
enum { CMD_TAP, CMD_NEXT, CMD_REPORT, CMD_PAY, CMD_CASH, CMD_RETRY, CMD_REFRESH, CMD_CODE, CMD_SESSION };
// The sale's phase: selling; the cash being counted; sent; paid; sent without a proven answer; a payment of another binding
// waits and nothing is sold here.
enum { PH_SELL, PH_CASH, PH_PAYING, PH_PAID, PH_UNCERTAIN, PH_BLOCKED };

// #4472 the one item a price tag shows: its name, its price and the business's currency; #4681 while a promotion runs,
// the regular price shown struck through beside it (-1: no promotion)
typedef struct { char name[64]; int64_t price_minor; char currency[4]; int64_t regular_minor; } tag_item_t;

// #4473 a seat display's place: its name and space code, the booking that holds it now and the next one today (local
// times of the business, "HH:MM"); never who booked
typedef struct {
    char name[48];
    char kind[8];
    char id[40];
    char ws[40];
    bool taken;
    char now_from[6], now_to[6];
    bool has_next;
    char next_from[6], next_to[6];
} seat_state_t;

// What the screen shows: a copy of the network task's state, taken under its lock.
typedef struct {
    char status[96];     // what the board is doing, or what went wrong
    product_t products[MAX_PRODUCTS];
    int n_products;
    roll_t roll;
    bool has_roll;
    bool online;
    // #4456 the payment: where the sale stands, what is due and given, and the receipt it got
    int phase;
    int64_t due, given;
    char paid_number[32];
    // #4508 the basket as the screen shows it at once, from the board's prices, until the server confirms it
    int shown_items;
    int64_t shown_total;
    bool unconfirmed;
    // #4519 where the board stands with the server (link_t, enroll.h) and the fingerprint the owner compares
    int link;
    char fingerprint[10];
    // #4589 the published layout's version the board holds (the layout itself is read through the screen's port)
    uint32_t layout_rev;
    // #4734 a board whose use the app chose: "tag", "seat", #4761 "kiosk" or (a board with a keypad) "till" once the
    // server named it, else ""
    char show[8];
    // #4472 a price tag: whether it has read its item, the item, and for how many minutes it could not read it again (-1: current)
    bool has_tag;
    tag_item_t tag;
    int tag_stale_min;
    // #4473 a seat display: whether it has read its place, the place, and for how many minutes it could not (-1: current)
    bool has_seat;
    seat_state_t seat;
    int seat_stale_min;
    // #4761 a kiosk: whether it has read its level, the level and its places, and for how many minutes it could not (-1:
    // current)
    bool has_kiosk;
    kiosk_t kiosk;
    int kiosk_stale_min;
    // #4457 the till's session, once the board reads it (a till board only)
    bool sess_on;
    session_t sess;
    uint32_t version;
} shared_t;
