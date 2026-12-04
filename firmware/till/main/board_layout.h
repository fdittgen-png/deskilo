// SPDX-License-Identifier: AGPL-3.0-or-later
// #4589 -- a till's published layout (till_layouts.layout, #4448) as the board draws it: its pages, each with the grid
// for the board's width (tablet, else phone, else desk), and on it every cell at its place with its span. An item key is
// mapped to the board's product it sells (or none, when the item is no longer sold); a category key names the page it
// opens. Fixed sizes, no allocation: the board has no PSRAM. No ESP-IDF in here: the host tests use it.
#pragma once
#include <stdbool.h>
#include <stdint.h>
#include "till_types.h"

struct cJSON;   // the screen includes this header without cJSON

#define BL_MAX_PAGES 6
#define BL_MAX_CELLS 24
#define BL_MAX_GRID 12      // a grid of more columns or rows than this is not drawn
#define BL_LABEL 24         // a page's name or a category key's label, cut at a whole character

// What a cell is. The board does the first eight; the others are drawn greyed out with their name.
typedef enum {
    BL_ITEM, BL_CATEGORY, BL_FUNCTION, BL_KEYPAD, BL_BASKET, BL_TOTAL,
    BL_CALCULATOR, BL_SCAN, BL_CUSTOMER, BL_PASSES, BL_CASH_NOTES, BL_OTHER
} bl_kind_t;

// What a function key runs: the board runs Take cash, Next customer and Quantity x; the others are greyed out.
typedef enum {
    BL_FN_PAY_CASH, BL_FN_PAY_CARD, BL_FN_NEXT, BL_FN_VOID, BL_FN_DISCOUNT, BL_FN_QUANTITY, BL_FN_PRICE,
    BL_FN_DEPOSIT, BL_FN_DRAWER, BL_FN_REPRINT, BL_FN_OTHER
} bl_fn_t;

typedef struct {
    uint8_t kind;        // bl_kind_t
    uint8_t col, row, col_span, row_span;
    int8_t arg;          // an item key's product index (-1: no longer sold); a category key's page (-1: none)
    uint8_t fn;          // a function key's bl_fn_t
    int8_t label;        // a category key's label in labels[] (-1: none)
} bl_cell_t;

typedef struct {
    char name[BL_LABEL];
    uint8_t cols, rows, n;
    bl_cell_t cells[BL_MAX_CELLS];
} bl_page_t;

typedef struct {
    uint8_t n_pages;
    bl_page_t pages[BL_MAX_PAGES];
    char labels[BL_MAX_CELLS][BL_LABEL];
    uint8_t n_labels;
    char over[8];        // #4452 terminal_bounds: "pages" or "keys" when the layout is past the board's ceiling, else ""
    bool tall;           // #4600: the layout says the till is held tall: the board turns its screen
} board_layout_t;

// #4600 -- whether [layout] says the till is held tall, and the grid sizes the board takes, in order, for the way it is held
// (answers how many; [sizes] points at them).
bool board_layout_tall(const struct cJSON *layout);
int board_layout_sizes(const struct cJSON *layout, const char *const **sizes);

// Reads [layout] (the catalogue's `layout`, may be NULL) into [out], mapping item keys to [products] (n of them).
// A page without a readable grid, a cell of unknown shape, or one that leaves its grid is left out. Answers the pages read.
// A layout of more than BL_MAX_PAGES drawable pages, or a page whose grid holds more than BL_MAX_CELLS cells, is past the
// board's ceiling: nothing of it is read (no page), out->over names which, and the answer is -1.
int board_layout_read(const struct cJSON *layout, const product_t *products, int n, board_layout_t *out);

// Whether the board draws [l] instead of its fixed screen: a key sells something on it (an item still sold, or a
// category key).
bool board_layout_sells(const board_layout_t *l);

// The widths of a row of [n] tabs: each as wide as its label needs ([content], padding included), and all of them with
// their [gap]s never wider than [avail]; when the labels do not fit, each gives up width in proportion to its own.
void board_layout_tab_widths(const int *content, int n, int avail, int gap, int *out);
