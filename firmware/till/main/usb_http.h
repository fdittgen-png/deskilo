// SPDX-License-Identifier: AGPL-3.0-or-later
// #4906 -- the HTTP/1.1 a board speaks over its USB link, where esp_http_client cannot go: the board runs TLS on the
// link's stream itself (mbedTLS over the cable) and writes its requests and reads the answers here. Pure C, host-tested
// (test/host/usb_http_test.c): a request is written whole; an answer is read as it comes, in any pieces, its body by its
// Content-Length, in chunks, or until the connection ends, and never past the board's buffer.
#pragma once
#include <stdbool.h>
#include <stddef.h>

typedef enum { UHP_MORE = 0, UHP_DONE = 1, UHP_E_BAD = -1, UHP_E_TOO_LONG = -2 } uhp_result_t;

typedef struct {
    int status;           // the answer's status code, once its status line is read
    bool keep_alive;      // the connection may carry the next request
    size_t body_len;      // the body's bytes read so far into the buffer
    long long date;       // #4906 the answer's Date header in seconds since 1970 (UTC); 0 without one
    // private
    char *body;
    size_t cap;
    int state;
    char line[256];
    size_t line_len;
    long remaining;       // the bytes still to read of a Content-Length body or of the current chunk; -1: none
    bool chunked;
    bool until_close;
} uhp_t;

// Starts reading an answer into [body] (at most [cap] - 1 bytes, kept NUL-terminated).
void uhp_init(uhp_t *p, char *body, size_t cap);
// Reads the next [n] bytes of the answer. UHP_DONE once the whole answer is read; UHP_MORE while it is not.
uhp_result_t uhp_feed(uhp_t *p, const char *data, size_t n);
// The connection ended: UHP_DONE for an answer whose body runs until the end, UHP_E_BAD for one cut short.
uhp_result_t uhp_finish(uhp_t *p);

// Writes a request into [out]: [method] [path] to [host], the installation's public key as apikey and bearer, JSON, and
// [body_len] bytes of body to follow. The number of bytes, or 0 when [cap] is too small.
size_t uhr_write(char *out, size_t cap, const char *method, const char *host, const char *path, const char *anon,
                 size_t body_len);

// #4906 -- a UTC civil time in seconds since 1970 (month 1..12); what a certificate's dates and an HTTP date are read as.
long long uh_epoch(int year, int month, int day, int hour, int minute, int second);

// #4906 -- an HTTP date (IMF-fixdate, "Sun, 13 Dec 2026 10:00:00 GMT") in seconds since 1970, UTC; 0 when it is not one.
long long uhp_http_date(const char *s);

// #4906 -- the host and the path of the board's server address (https://host[:port][/path], already checked by
// server_url_ok), each into its buffer: the path without a trailing '/'. False for a port other than 443 (the link
// carries 443 only) or a part longer than its buffer.
bool uh_split_url(const char *url, char *host, size_t hcap, char *path, size_t pcap);
