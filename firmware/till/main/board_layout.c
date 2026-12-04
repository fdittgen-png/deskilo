// SPDX-License-Identifier: AGPL-3.0-or-later
#include "board_layout.h"
#include "cJSON.h"
#include <stdio.h>
#include <string.h>
#include "text_copy.h"

// #4600 -- the sizes in the order the board takes them, by the way the layout says the till is held: wide, the tablet's
// grid and the phone's turned wide; tall (the board turned), the tablet's turned tall and the phone's. A layout that says
// nothing is read as before: its 480 x 320 is closest to a tablet's.
static const char *const PLAIN[] = {"tablet", "phone", "desk"};
static const char *const WIDE[] = {"tablet", "phone_wide", "desk", "phone"};
static const char *const TALL[] = {"tablet_tall", "phone", "tablet", "desk"};

static const struct { const char *wire; bl_kind_t kind; } KINDS[] = {
    {"item_key", BL_ITEM}, {"category_key", BL_CATEGORY}, {"function_key", BL_FUNCTION}, {"keypad", BL_KEYPAD},
    {"basket", BL_BASKET}, {"total_display", BL_TOTAL}, {"calculator", BL_CALCULATOR}, {"scan_field", BL_SCAN},
    {"customer_note", BL_CUSTOMER}, {"studio_passes", BL_PASSES}, {"cash_notes", BL_CASH_NOTES},
};
static const struct { const char *wire; bl_fn_t fn; } FNS[] = {
    {"pay_cash", BL_FN_PAY_CASH}, {"pay_card", BL_FN_PAY_CARD}, {"next_customer", BL_FN_NEXT}, {"void_line", BL_FN_VOID},
    {"line_discount", BL_FN_DISCOUNT}, {"quantity_times", BL_FN_QUANTITY}, {"price_override", BL_FN_PRICE},
    {"deposit_return", BL_FN_DEPOSIT}, {"open_drawer", BL_FN_DRAWER}, {"reprint_last", BL_FN_REPRINT},
};

static int int_of(const cJSON *o, const char *key, int fallback) {
    const cJSON *v = cJSON_GetObjectItemCaseSensitive(o, key);
    return cJSON_IsNumber(v) && v->valuedouble == (double)v->valueint ? v->valueint : fallback;
}
static const char *str_of(const cJSON *o, const char *key) {
    const cJSON *v = cJSON_GetObjectItemCaseSensitive(o, key);
    return cJSON_IsString(v) ? v->valuestring : NULL;
}

static bool read_cell(const cJSON *c, int cols, int rows, const product_t *products, int n, board_layout_t *out,
                      bl_cell_t *cell) {
    const char *kind = str_of(c, "kind");
    if (!kind) return false;
    int col = int_of(c, "col", -1), row = int_of(c, "row", -1);
    int cs = int_of(c, "col_span", 1), rs = int_of(c, "row_span", 1);
    if (col < 0 || row < 0 || cs < 1 || rs < 1 || col + cs > cols || row + rs > rows) return false;
    memset(cell, 0, sizeof *cell);
    cell->kind = BL_OTHER;
    for (size_t i = 0; i < sizeof KINDS / sizeof KINDS[0]; i++)
        if (!strcmp(kind, KINDS[i].wire)) cell->kind = KINDS[i].kind;
    cell->col = (uint8_t)col; cell->row = (uint8_t)row; cell->col_span = (uint8_t)cs; cell->row_span = (uint8_t)rs;
    cell->arg = -1;
    cell->label = -1;
    cell->fn = BL_FN_OTHER;
    const cJSON *params = cJSON_GetObjectItemCaseSensitive(c, "params");
    if (cell->kind == BL_ITEM) {
        const char *id = str_of(params, "item_id");
        for (int i = 0; id && i < n && cell->arg < 0; i++)
            if (!strcmp(products[i].id, id)) cell->arg = (int8_t)i;
    } else if (cell->kind == BL_CATEGORY) {
        int page = int_of(params, "page", -1);   // the layout's page; mapped to the board's below
        cell->arg = page >= 0 && page <= INT8_MAX ? (int8_t)page : -1;
        const char *label = str_of(params, "label");
        if (label && label[0] && out->n_labels < BL_MAX_CELLS) {
            utf8_copy(out->labels[out->n_labels], BL_LABEL, label);
            cell->label = (int8_t)out->n_labels++;
        }
    } else if (cell->kind == BL_FUNCTION) {
        const char *fn = str_of(params, "function");
        for (size_t i = 0; fn && i < sizeof FNS / sizeof FNS[0]; i++)
            if (!strcmp(fn, FNS[i].wire)) cell->fn = (uint8_t)FNS[i].fn;
    }
    return true;
}

// Whether any page's grid of [size] holds a key that sells: an item key or a category key.
static bool size_sells(const cJSON *pages, const char *size) {
    const cJSON *page, *cell;
    cJSON_ArrayForEach(page, pages) {
        const cJSON *grid = cJSON_GetObjectItemCaseSensitive(cJSON_GetObjectItemCaseSensitive(page, "grids"), size);
        cJSON_ArrayForEach(cell, cJSON_GetObjectItemCaseSensitive(grid, "cells")) {
            const char *kind = str_of(cell, "kind");
            if (kind && (!strcmp(kind, "item_key") || !strcmp(kind, "category_key"))) return true;
        }
    }
    return false;
}

bool board_layout_tall(const cJSON *layout) {
    const char *o = str_of(layout, "orientation");
    return o && !strcmp(o, "tall");
}

int board_layout_sizes(const cJSON *layout, const char *const **sizes) {
    const char *o = str_of(layout, "orientation");
    if (o && !strcmp(o, "tall")) { *sizes = TALL; return 4; }
    if (o && !strcmp(o, "wide")) { *sizes = WIDE; return 4; }
    *sizes = PLAIN;
    return 3;
}

int board_layout_read(const cJSON *layout, const product_t *products, int n, board_layout_t *out) {
    memset(out, 0, sizeof *out);
    out->tall = board_layout_tall(layout);
    const char *const *sizes;
    int ns = board_layout_sizes(layout, &sizes);
    const cJSON *pages = cJSON_GetObjectItemCaseSensitive(layout, "pages"), *page;
    // the board's width first; a size laid out with nothing to sell gives way to the first one that sells (an owner who
    // lays out the phone only still sees the keys on the board)
    int first = 0, at = -1;
    int8_t src[BL_MAX_PAGES];   // the layout's index of each page the board read
    for (int s = 0; s < ns; s++)
        if (size_sells(pages, sizes[s])) { first = s; break; }
    cJSON_ArrayForEach(page, pages) {
        at++;
        if (at > INT8_MAX) break;
        const cJSON *grids = cJSON_GetObjectItemCaseSensitive(page, "grids"), *grid = NULL;
        for (int k = 0; k < ns && !cJSON_IsObject(grid); k++) grid = cJSON_GetObjectItemCaseSensitive(grids, sizes[(first + k) % ns]);
        int cols = int_of(grid, "cols", 0), rows = int_of(grid, "rows", 0);
        if (cols < 1 || rows < 1 || cols > BL_MAX_GRID || rows > BL_MAX_GRID) continue;
        // #4452 terminal_bounds -- one page or one key past the ceiling: the layout is refused whole, never drawn in part
        const char *over = out->n_pages >= BL_MAX_PAGES ? "pages"
                         : cJSON_GetArraySize(cJSON_GetObjectItemCaseSensitive(grid, "cells")) > BL_MAX_CELLS ? "keys" : NULL;
        if (over) {
            memset(out, 0, sizeof *out);
            out->tall = board_layout_tall(layout);
            snprintf(out->over, sizeof out->over, "%s", over);
            return -1;
        }
        src[out->n_pages] = (int8_t)at;
        bl_page_t *p = &out->pages[out->n_pages++];
        const char *name = str_of(page, "name");
        utf8_copy(p->name, sizeof p->name, name ? name : "");
        p->cols = (uint8_t)cols; p->rows = (uint8_t)rows;
        const cJSON *cell;
        cJSON_ArrayForEach(cell, cJSON_GetObjectItemCaseSensitive(grid, "cells")) {
            if (p->n >= BL_MAX_CELLS) break;
            if (read_cell(cell, cols, rows, products, n, out, &p->cells[p->n])) p->n++;
        }
    }
    // a category key opens the page it names as the board read it (a page left out before it moves the others up);
    // one naming a page that was not read opens none
    for (int i = 0; i < out->n_pages; i++)
        for (int k = 0; k < out->pages[i].n; k++) {
            bl_cell_t *c = &out->pages[i].cells[k];
            if (c->kind != BL_CATEGORY || c->arg < 0) continue;
            int8_t to = -1;
            for (int j = 0; j < out->n_pages && to < 0; j++)
                if (src[j] == c->arg) to = (int8_t)j;
            c->arg = to;
        }
    return out->n_pages;
}

bool board_layout_sells(const board_layout_t *l) {
    for (int i = 0; i < l->n_pages; i++)
        for (int k = 0; k < l->pages[i].n; k++) {
            const bl_cell_t *c = &l->pages[i].cells[k];
            if ((c->kind == BL_ITEM && c->arg >= 0) || (c->kind == BL_CATEGORY && c->arg >= 0)) return true;
        }
    return false;
}

void board_layout_tab_widths(const int *content, int n, int avail, int gap, int *out) {
    if (n <= 0) return;
    int space = avail - gap * (n - 1), total = 0;
    for (int i = 0; i < n; i++) total += content[i] > 0 ? content[i] : 1;
    for (int i = 0; i < n; i++) {
        int want = content[i] > 0 ? content[i] : 1;
        // a label that fits keeps its width; when they do not, each shrinks by the same share (never below a pixel)
        out[i] = total <= space ? want : (space > 0 ? (int)((long)want * space / total) : 1);
        if (out[i] < 1) out[i] = 1;
    }
}
