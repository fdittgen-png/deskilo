// SPDX-License-Identifier: AGPL-3.0-or-later
// #4589 host tests of the layout the board draws (main/board_layout.c):
//   grid      -- each page takes the tablet grid, else the phone's, else the desk's; a size with nothing to sell gives way to one that sells
//   cells     -- every cell at its place, with its span and kind; a function key's function; unknown kinds kept, greyed
//   items     -- an item key maps to the board's product, one no longer sold to none
//   pages     -- a page's name and a category key's page and label; a page not read is opened by none
//   bounded   -- at most 6 pages and 24 cells; a cell outside its grid or of no readable shape is left out
//   sells     -- only a layout with an item still sold or a category key replaces the fixed screen
// Run: ./run.sh (exit 0 = all passed).
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "cJSON.h"
#include "board_layout.h"

static int failed, passed;
#define CHECK(cond, what) do { if (cond) passed++; else { failed++; printf("FAIL %s:%d %s\n", __FILE__, __LINE__, what); } } while (0)

static product_t P[2] = {{.id = "tea", .name = "Tea", .price_minor = 250}, {.id = "cake", .name = "Cake", .price_minor = 400}};
static board_layout_t L;

static int read_layout(const char *json) {
    cJSON *j = cJSON_Parse(json);
    int n = board_layout_read(j, P, 2, &L);
    cJSON_Delete(j);
    return n;
}

static void grid_and_cells(void) {
    int n = read_layout("{\"pages\":[{\"name\":\"Boissons\",\"grids\":{"
        "\"desk\":{\"cols\":12,\"rows\":6,\"cells\":[]},"
        "\"phone\":{\"cols\":4,\"rows\":8,\"cells\":[]},"
        "\"tablet\":{\"cols\":8,\"rows\":6,\"cells\":["
        "{\"kind\":\"basket\",\"col\":0,\"row\":0,\"col_span\":4,\"row_span\":4},"
        "{\"kind\":\"total_display\",\"col\":0,\"row\":4,\"col_span\":4,\"row_span\":1},"
        "{\"kind\":\"function_key\",\"col\":0,\"row\":5,\"col_span\":2,\"row_span\":1,\"params\":{\"function\":\"pay_cash\"}},"
        "{\"kind\":\"function_key\",\"col\":2,\"row\":5,\"col_span\":2,\"row_span\":1,\"params\":{\"function\":\"pay_card\"}},"
        "{\"kind\":\"function_key\",\"col\":4,\"row\":5,\"col_span\":4,\"row_span\":1,\"params\":{\"function\":\"next_customer\"}},"
        "{\"kind\":\"cash_notes\",\"col\":4,\"row\":4,\"col_span\":4,\"row_span\":1},"
        "{\"kind\":\"hologram\",\"col\":7,\"row\":0}]}}}]}");
    CHECK(n == 1, "one page");
    const bl_page_t *p = &L.pages[0];
    CHECK(!strcmp(p->name, "Boissons"), "the page keeps its name");
    CHECK(p->cols == 8 && p->rows == 6, "the tablet grid, before the phone's and the desk's");
    CHECK(p->n == 7, "every cell, an unknown kind kept to be drawn greyed out");
    CHECK(p->cells[0].kind == BL_BASKET && p->cells[0].col_span == 4 && p->cells[0].row_span == 4, "the basket with its span");
    CHECK(p->cells[1].kind == BL_TOTAL && p->cells[1].row == 4, "the total at its row");
    CHECK(p->cells[2].kind == BL_FUNCTION && p->cells[2].fn == BL_FN_PAY_CASH, "Take cash");
    CHECK(p->cells[3].fn == BL_FN_PAY_CARD, "Take a card");
    CHECK(p->cells[4].fn == BL_FN_NEXT && p->cells[4].col == 4, "Next customer at its column");
    CHECK(p->cells[5].kind == BL_CASH_NOTES, "the cash notes");
    CHECK(p->cells[6].kind == BL_OTHER, "a kind the board does not know");
    CHECK(!board_layout_sells(&L), "nothing to sell: the fixed screen stands");

    read_layout("{\"pages\":[{\"grids\":{\"phone\":{\"cols\":4,\"rows\":8,\"cells\":["
        "{\"kind\":\"item_key\",\"col\":0,\"row\":0,\"params\":{\"item_id\":\"tea\"}}]}}}]}");
    CHECK(L.n_pages == 1 && L.pages[0].cols == 4, "the phone grid without a tablet one");

    // the owner laid out keys on the phone only: the tablet grid sells nothing, so every page takes the phone's
    read_layout("{\"pages\":["
        "{\"name\":\"Boissons\",\"grids\":{\"tablet\":{\"cols\":8,\"rows\":6,\"cells\":["
        "{\"kind\":\"basket\",\"col\":0,\"row\":0,\"col_span\":4,\"row_span\":4}]},"
        "\"phone\":{\"cols\":4,\"rows\":8,\"cells\":["
        "{\"kind\":\"item_key\",\"col\":0,\"row\":0,\"params\":{\"item_id\":\"tea\"}},"
        "{\"kind\":\"item_key\",\"col\":1,\"row\":0,\"params\":{\"item_id\":\"cake\"}}]}}},"
        "{\"name\":\"Plats\",\"grids\":{\"tablet\":{\"cols\":8,\"rows\":6,\"cells\":[]},"
        "\"phone\":{\"cols\":4,\"rows\":8,\"cells\":[]}}}]}");
    CHECK(L.n_pages == 2 && L.pages[0].cols == 4 && L.pages[1].cols == 4, "a grid that sells nothing gives way to the phone's");
    CHECK(L.pages[0].n == 2 && L.pages[0].cells[1].arg == 1, "the phone's keys, on their products");
    CHECK(board_layout_sells(&L), "the phone's keys sell: the layout is drawn");
}

static void items_and_pages(void) {
    read_layout("{\"pages\":["
        "{\"name\":\"Drinks\",\"grids\":{\"tablet\":{\"cols\":4,\"rows\":3,\"cells\":["
        "{\"kind\":\"item_key\",\"col\":0,\"row\":0,\"params\":{\"item_id\":\"cake\"}},"
        "{\"kind\":\"item_key\",\"col\":1,\"row\":0,\"params\":{\"item_id\":\"gone\"}},"
        "{\"kind\":\"category_key\",\"col\":2,\"row\":0,\"params\":{\"page\":1,\"label\":\"Food\"}},"
        "{\"kind\":\"category_key\",\"col\":3,\"row\":0,\"params\":{\"page\":4,\"label\":\"Nowhere\"}}]}}},"
        "{\"name\":\"Food\",\"grids\":{\"tablet\":{\"cols\":4,\"rows\":3,\"cells\":["
        "{\"kind\":\"item_key\",\"col\":0,\"row\":0,\"params\":{\"item_id\":\"tea\"}}]}}}]}");
    const bl_page_t *p = &L.pages[0];
    CHECK(L.n_pages == 2, "two pages");
    CHECK(p->cells[0].arg == 1, "an item key sells the board's product");
    CHECK(p->cells[1].arg == -1, "an item no longer sold: no product");
    CHECK(p->cells[2].arg == 1 && p->cells[2].label >= 0 && !strcmp(L.labels[p->cells[2].label], "Food"), "a category key opens its page, with its label");
    CHECK(p->cells[3].arg == -1, "a page that was not read is opened by none");
    CHECK(board_layout_sells(&L), "an item still sold: the board draws the layout");
    CHECK(L.pages[1].cells[0].arg == 0, "the second page's key");

    read_layout("{\"pages\":[{\"grids\":{\"tablet\":{\"cols\":4,\"rows\":3,\"cells\":["
        "{\"kind\":\"item_key\",\"col\":0,\"row\":0,\"params\":{\"item_id\":\"gone\"}}]}}}]}");
    CHECK(!board_layout_sells(&L), "only items no longer sold: the fixed screen stands");
}

static void bounded(void) {
    char json[16384] = "{\"pages\":[";
    for (int pg = 0; pg < 8; pg++) {
        strcat(json, pg ? ",{\"grids\":{\"tablet\":{\"cols\":6,\"rows\":6,\"cells\":[" : "{\"grids\":{\"tablet\":{\"cols\":6,\"rows\":6,\"cells\":[");
        for (int c = 0; c < 30; c++) {
            char cell[96];
            snprintf(cell, sizeof cell, "%s{\"kind\":\"item_key\",\"col\":%d,\"row\":%d,\"params\":{\"item_id\":\"tea\"}}", c ? "," : "", c % 6, c / 6);
            strcat(json, cell);
        }
        strcat(json, "]}}}");
    }
    strcat(json, "]}");
    // #4452 terminal_bounds: past the ceiling nothing is drawn, never the first pages or keys of it (the fixture's
    // seven_pages_refused_whole and twenty_five_keys_refused_whole hold the edges)
    CHECK(read_layout(json) == -1 && L.n_pages == 0 && !strcmp(L.over, "keys"), "thirty keys a page: refused whole");

    read_layout("{\"pages\":[{\"grids\":{\"tablet\":{\"cols\":4,\"rows\":3,\"cells\":["
        "{\"kind\":\"basket\",\"col\":3,\"row\":0,\"col_span\":2},"
        "{\"kind\":\"basket\",\"col\":0,\"row\":2,\"row_span\":2},"
        "{\"kind\":\"basket\",\"col\":-1,\"row\":0},"
        "{\"kind\":\"basket\",\"col\":\"a\",\"row\":0},"
        "{\"col\":0,\"row\":0},"
        "{\"kind\":\"basket\",\"col\":0,\"row\":0,\"col_span\":0},"
        "{\"kind\":\"total_display\",\"col\":0,\"row\":0,\"col_span\":4,\"row_span\":3}]}}},"
        "{\"grids\":{\"tablet\":{\"cols\":40,\"rows\":3,\"cells\":[]}}},"
        "{\"grids\":{}}]}");
    CHECK(L.n_pages == 1, "a page without a grid the board can draw is left out");
    CHECK(L.pages[0].n == 1 && L.pages[0].cells[0].kind == BL_TOTAL, "only the cell inside its grid, of a readable shape");
    CHECK(read_layout("null") == 0 && !board_layout_sells(&L), "no layout: no page");
    CHECK(board_layout_read(NULL, P, 2, &L) == 0, "a missing layout: no page");
}

// #4452 (E01B) -- the contract's published layouts (contracts/embedded_till/v1/fixtures/layout_cases.json, which the app's
// Dart reference reads too): what the board read, written in the fixture's words, is the case's `board`.
static const char *const KIND_WIRE[] = {
    [BL_ITEM] = "item_key", [BL_CATEGORY] = "category_key", [BL_FUNCTION] = "function_key", [BL_KEYPAD] = "keypad",
    [BL_BASKET] = "basket", [BL_TOTAL] = "total_display", [BL_CALCULATOR] = "calculator", [BL_SCAN] = "scan_field",
    [BL_CUSTOMER] = "customer_note", [BL_PASSES] = "studio_passes", [BL_CASH_NOTES] = "cash_notes", [BL_OTHER] = "other",
};
static const char *const FN_WIRE[] = {
    [BL_FN_PAY_CASH] = "pay_cash", [BL_FN_PAY_CARD] = "pay_card", [BL_FN_NEXT] = "next_customer", [BL_FN_VOID] = "void_line",
    [BL_FN_DISCOUNT] = "line_discount", [BL_FN_QUANTITY] = "quantity_times", [BL_FN_PRICE] = "price_override",
    [BL_FN_DEPOSIT] = "deposit_return", [BL_FN_DRAWER] = "open_drawer", [BL_FN_REPRINT] = "reprint_last", [BL_FN_OTHER] = "other",
};

static cJSON *board_view(const board_layout_t *l, const product_t *products) {
    cJSON *view = cJSON_CreateObject(), *pages = cJSON_AddArrayToObject(view, "pages");
    cJSON_AddBoolToObject(view, "sells", board_layout_sells(l));
    if (l->over[0]) cJSON_AddStringToObject(view, "over", l->over);
    if (l->tall) cJSON_AddTrueToObject(view, "tall");   // #4600: the board turns its screen
    for (int i = 0; i < l->n_pages; i++) {
        const bl_page_t *p = &l->pages[i];
        cJSON *page = cJSON_CreateObject(), *cells = cJSON_CreateArray();
        cJSON_AddStringToObject(page, "name", p->name);
        cJSON_AddNumberToObject(page, "cols", p->cols);
        cJSON_AddNumberToObject(page, "rows", p->rows);
        for (int k = 0; k < p->n; k++) {
            const bl_cell_t *c = &p->cells[k];
            cJSON *cell = cJSON_CreateObject();
            cJSON_AddStringToObject(cell, "kind", KIND_WIRE[c->kind]);
            cJSON_AddNumberToObject(cell, "col", c->col);
            cJSON_AddNumberToObject(cell, "row", c->row);
            cJSON_AddNumberToObject(cell, "col_span", c->col_span);
            cJSON_AddNumberToObject(cell, "row_span", c->row_span);
            if (c->kind == BL_ITEM) {
                if (c->arg >= 0) cJSON_AddStringToObject(cell, "item", products[c->arg].id); else cJSON_AddNullToObject(cell, "item");
            } else if (c->kind == BL_CATEGORY) {
                if (c->arg >= 0) cJSON_AddNumberToObject(cell, "page", c->arg); else cJSON_AddNullToObject(cell, "page");
                if (c->label >= 0) cJSON_AddStringToObject(cell, "label", l->labels[c->label]); else cJSON_AddNullToObject(cell, "label");
            } else if (c->kind == BL_FUNCTION) {
                cJSON_AddStringToObject(cell, "function", FN_WIRE[c->fn]);
            }
            cJSON_AddItemToArray(cells, cell);
        }
        cJSON_AddItemToObject(page, "cells", cells);
        cJSON_AddItemToArray(pages, page);
    }
    return view;
}

static void contract_cases(const char *path) {
    FILE *f = fopen(path, "rb");
    CHECK(f != NULL, "the contract's layout fixture is readable");
    if (!f) return;
    static char text[65536];
    size_t n = fread(text, 1, sizeof text - 1, f);
    fclose(f);
    CHECK(n < sizeof text - 1, "the fixture fits the reader");
    text[n] = 0;
    cJSON *doc = cJSON_Parse(text);
    product_t products[MAX_PRODUCTS];
    int np = 0;
    const cJSON *pr, *c;
    cJSON_ArrayForEach(pr, cJSON_GetObjectItem(doc, "products")) {
        if (np >= MAX_PRODUCTS) break;
        memset(&products[np], 0, sizeof products[np]);
        snprintf(products[np].id, sizeof products[np].id, "%s", cJSON_GetObjectItem(pr, "id")->valuestring);
        snprintf(products[np].name, sizeof products[np].name, "%s", cJSON_GetObjectItem(pr, "name")->valuestring);
        products[np].price_minor = atoi(cJSON_GetObjectItem(pr, "price_minor")->valuestring);
        np++;
    }
    int cases = 0;
    cJSON_ArrayForEach(c, cJSON_GetObjectItem(doc, "cases")) {
        board_layout_read(cJSON_GetObjectItem(c, "layout"), products, np, &L);
        cJSON *view = board_view(&L, products);
        bool same = cJSON_Compare(view, cJSON_GetObjectItem(c, "board"), true);
        if (!same) {
            char *got = cJSON_PrintUnformatted(view);
            printf("  %s drew %s\n", cJSON_GetObjectItem(c, "name")->valuestring, got);
            free(got);
        }
        CHECK(same, cJSON_GetObjectItem(c, "name")->valuestring);
        cJSON_Delete(view);
        cases++;
    }
    CHECK(cases > 0, "the fixture names cases");
    cJSON_Delete(doc);
}

// #4589 -- the tabs: as wide as their names when they fit; shrunk in proportion, never wider together, when they do not.
static void tab_widths(void) {
    int out[3];
    const int fit[] = {70, 50};
    board_layout_tab_widths(fit, 2, 312, 4, out);
    CHECK(out[0] == 70 && out[1] == 50, "two short names keep their widths and leave the rest of the row free");
    const int wide[] = {300, 100, 200};
    board_layout_tab_widths(wide, 3, 308, 4, out);
    CHECK(out[0] + out[1] + out[2] + 2 * 4 <= 308, "names too wide together never pass the row");
    CHECK(out[0] == 150 && out[1] == 50 && out[2] == 100, "each gives up width in proportion to its own");
    const int none[] = {0};
    board_layout_tab_widths(none, 1, 100, 4, out);
    CHECK(out[0] == 1, "an empty name still has a tab");
}

int main(int argc, char **argv) {
    tab_widths();
    grid_and_cells();
    items_and_pages();
    bounded();
    contract_cases(argc > 1 ? argv[1] : "contracts/embedded_till/v1/fixtures/layout_cases.json");
    printf("board_layout: %d passed, %d failed\n", passed, failed);
    return failed ? 1 : 0;
}
