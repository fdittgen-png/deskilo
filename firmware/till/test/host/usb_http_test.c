// SPDX-License-Identifier: AGPL-3.0-or-later
// #4906 -- the USB link's HTTP/1.1: answers read whole when fed in any pieces (one byte at a time included), by
// Content-Length, in chunks and until the connection ends; a body past the board's buffer refused, never read in part;
// a broken status line or chunk refused; bytes after an answer not taken into it; a request written whole.
#include <stdio.h>
#include <string.h>

#include "usb_http.h"

static int failed;
#define CHECK(c, ...) do { if (!(c)) { failed++; printf("FAIL: "); printf(__VA_ARGS__); printf("\n"); } } while (0)

static char body[128];

// [answer] fed in pieces of [step] bytes; the result of the last feed (or of the finish when [finish])
static uhp_result_t read_in(uhp_t *p, const char *answer, size_t step, int finish) {
    uhp_init(p, body, sizeof body);
    size_t n = strlen(answer);
    uhp_result_t r = UHP_MORE;
    for (size_t i = 0; i < n && r == UHP_MORE; i += step) r = uhp_feed(p, answer + i, i + step > n ? n - i : step);
    if (finish && r == UHP_MORE) r = uhp_finish(p);
    return r;
}

int main(void) {
    uhp_t p;
    const char *sized = "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: 13\r\n\r\n{\"ok\":true}\r\n";
    const char *chunked = "HTTP/1.1 409 Conflict\r\nTransfer-Encoding: chunked\r\n\r\n7\r\n{\"code\"\r\n5\r\n:\"x\"}\r\n0\r\n\r\n";
    const char *closing = "HTTP/1.0 200 OK\r\n\r\nall of it";
    for (size_t step = 1; step <= 40; step += 13) {
        CHECK(read_in(&p, sized, step, 0) == UHP_DONE && p.status == 200 && !strcmp(body, "{\"ok\":true}\r\n") && p.keep_alive,
              "a Content-Length answer, in pieces of %zu", step);
        CHECK(read_in(&p, chunked, step, 0) == UHP_DONE && p.status == 409 && !strcmp(body, "{\"code\":\"x\"}"),
              "a chunked answer, in pieces of %zu: '%s'", step, body);
        CHECK(read_in(&p, closing, step, 1) == UHP_DONE && !strcmp(body, "all of it") && !p.keep_alive,
              "a body until the connection ends, in pieces of %zu", step);
    }
    CHECK(read_in(&p, "HTTP/1.1 204 No Content\r\n\r\n", 5, 0) == UHP_DONE && p.body_len == 0, "a 204 has no body");
    CHECK(read_in(&p, "HTTP/1.1 200 OK\r\nConnection: close\r\nContent-Length: 2\r\n\r\nhi", 3, 0) == UHP_DONE && !p.keep_alive,
          "Connection: close is kept");

    // never read in part: a body past the buffer is refused at its length, or as the chunks pass it
    CHECK(read_in(&p, "HTTP/1.1 200 OK\r\nContent-Length: 500\r\n\r\n", 7, 0) == UHP_E_TOO_LONG, "a declared length past the buffer");
    char big[400];
    int at = snprintf(big, sizeof big, "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n");
    for (int i = 0; i < 3; i++) at += snprintf(big + at, sizeof big - at, "40\r\n%064d\r\n", 0);
    CHECK(read_in(&p, big, 9, 0) == UHP_E_TOO_LONG, "chunks past the buffer");
    CHECK(read_in(&p, "HTTP/1.0 200 OK\r\n\r\n", 4, 0) == UHP_MORE && uhp_feed(&p, big, 200) == UHP_E_TOO_LONG,
          "a body until the end past the buffer");

    // broken answers
    CHECK(read_in(&p, "HTP/1.1 200 OK\r\n", 3, 0) == UHP_E_BAD, "a broken status line");
    CHECK(read_in(&p, "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\nzz\r\n", 3, 0) == UHP_E_BAD, "a broken chunk size");
    CHECK(read_in(&p, "HTTP/1.1 200 OK\r\nContent-Length: 5\r\n\r\nab", 3, 1) == UHP_E_BAD, "an answer cut short");
    CHECK(read_in(&p, "HTTP/1.1 200 OK\r\nno colon here\r\n\r\n", 3, 0) == UHP_E_BAD, "a header without a colon");

    // bytes after the answer are not taken into it
    uhp_init(&p, body, sizeof body);
    const char *two = "HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nokHTTP/1.1 500";
    CHECK(uhp_feed(&p, two, strlen(two)) == UHP_DONE && !strcmp(body, "ok"), "the next answer's bytes are left alone");

    // a request written whole, or not at all
    char req[400];
    size_t n = uhr_write(req, sizeof req, "POST", "ref.supabase.co", "/functions/v1/embedded-till", "sb_publishable_x", 17);
    CHECK(n > 0 && strstr(req, "POST /functions/v1/embedded-till HTTP/1.1\r\n") == req && strstr(req, "Host: ref.supabase.co\r\n")
              && strstr(req, "apikey: sb_publishable_x\r\n") && strstr(req, "Authorization: Bearer sb_publishable_x\r\n")
              && strstr(req, "Content-Length: 17\r\n") && !strcmp(req + n - 4, "\r\n\r\n"),
          "a request is written with its headers");
    CHECK(uhr_write(req, 20, "POST", "h", "/p", "k", 0) == 0, "a request that does not fit is not written");

    if (failed) { printf("%d failed\n", failed); return 1; }
    printf("usb_http: all passed\n");
    return 0;
}
