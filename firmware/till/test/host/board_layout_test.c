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
    CHECK(read_layout(json) == BL_MAX_PAGES, "at most six pages");
    CHECK(L.pages[0].n == BL_MAX_CELLS, "at most twenty-four cells a page");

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

int main(void) {
    grid_and_cells();
    items_and_pages();
    bounded();
    printf("board_layout: %d passed, %d failed\n", passed, failed);
    return failed ? 1 : 0;
}
