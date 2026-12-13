// SPDX-License-Identifier: AGPL-3.0-or-later
// #4906 -- the HTTP/1.1 of the USB link (usb_http.h).
#include "usb_http.h"

#include <ctype.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// Case-insensitive comparisons of our own: main/strings.h (the board's texts) shadows the system <strings.h> here.
static bool same_word(const char *a, const char *b) {
    for (; *a && *b; a++, b++)
        if (tolower((unsigned char)*a) != tolower((unsigned char)*b)) return false;
    return *a == *b;
}

static bool has_word(const char *hay, const char *word) {
    size_t n = strlen(word);
    for (; *hay; hay++) {
        size_t i = 0;
        while (i < n && hay[i] && tolower((unsigned char)hay[i]) == tolower((unsigned char)word[i])) i++;
        if (i == n) return true;
    }
    return false;
}

enum { S_STATUS, S_HEADERS, S_BODY, S_CHUNK_SIZE, S_CHUNK_DATA, S_CHUNK_END, S_TRAILERS, S_DONE };

void uhp_init(uhp_t *p, char *body, size_t cap) {
    memset(p, 0, sizeof *p);
    p->body = body;
    p->cap = cap;
    p->remaining = -1;
    p->keep_alive = true;   // HTTP/1.1 keeps the connection unless the answer says close
    if (cap) body[0] = 0;
}

static uhp_result_t put_body(uhp_t *p, char c) {
    if (p->body_len + 1 >= p->cap) return UHP_E_TOO_LONG;
    p->body[p->body_len++] = c;
    p->body[p->body_len] = 0;
    return UHP_MORE;
}

// One line of the status, the headers, a chunk size or the trailers, without its CRLF
static uhp_result_t take_line(uhp_t *p) {
    char *l = p->line;
    switch (p->state) {
    case S_STATUS: {
        int major, minor, status;
        if (sscanf(l, "HTTP/%d.%d %d", &major, &minor, &status) != 3 || status < 100 || status > 599) return UHP_E_BAD;
        p->status = status;
        if (major == 1 && minor == 0) p->keep_alive = false;
        p->state = S_HEADERS;
        return UHP_MORE;
    }
    case S_HEADERS:
        if (!*l) {   // the end of the headers
            if (p->status == 204 || p->status == 304) { p->state = S_DONE; return UHP_DONE; }
            if (p->chunked) { p->state = S_CHUNK_SIZE; return UHP_MORE; }
            if (p->remaining == 0) { p->state = S_DONE; return UHP_DONE; }
            if (p->remaining < 0) { p->until_close = true; p->keep_alive = false; }
            p->state = S_BODY;
            return UHP_MORE;
        }
        {
            char *colon = strchr(l, ':');
            if (!colon) return UHP_E_BAD;
            *colon = 0;
            char *v = colon + 1;
            while (*v == ' ' || *v == '\t') v++;
            if (same_word(l, "Content-Length")) {
                char *end;
                long n = strtol(v, &end, 10);
                if (end == v || n < 0) return UHP_E_BAD;
                if ((size_t)n >= p->cap) return UHP_E_TOO_LONG;   // never read in part: refused before its first byte
                p->remaining = n;
            } else if (same_word(l, "Transfer-Encoding")) {
                if (has_word(v, "chunked")) p->chunked = true;
            } else if (same_word(l, "Connection")) {
                if (has_word(v, "close")) p->keep_alive = false;
            } else if (same_word(l, "Date")) {
                p->date = uhp_http_date(v);
            }
        }
        return UHP_MORE;
    case S_CHUNK_SIZE: {
        char *end;
        long n = strtol(l, &end, 16);
        if (end == l || n < 0) return UHP_E_BAD;
        if (n == 0) { p->state = S_TRAILERS; return UHP_MORE; }
        if (p->body_len + (size_t)n >= p->cap) return UHP_E_TOO_LONG;
        p->remaining = n;
        p->state = S_CHUNK_DATA;
        return UHP_MORE;
    }
    case S_CHUNK_END:
        if (*l) return UHP_E_BAD;   // a chunk's data is followed by an empty line
        p->state = S_CHUNK_SIZE;
        return UHP_MORE;
    case S_TRAILERS:
        if (!*l) { p->state = S_DONE; return UHP_DONE; }
        return UHP_MORE;
    default:
        return UHP_E_BAD;
    }
}

uhp_result_t uhp_feed(uhp_t *p, const char *data, size_t n) {
    for (size_t i = 0; i < n; i++) {
        char c = data[i];
        if (p->state == S_DONE) return UHP_DONE;   // bytes past the answer are not this answer's
        if (p->state == S_BODY || p->state == S_CHUNK_DATA) {
            uhp_result_t r = put_body(p, c);
            if (r != UHP_MORE) return r;
            if (!p->until_close && --p->remaining == 0) {
                if (p->state == S_BODY) { p->state = S_DONE; return UHP_DONE; }
                p->state = S_CHUNK_END;
            }
            continue;
        }
        if (c == '\r') continue;
        if (c != '\n') {
            if (p->line_len + 1 >= sizeof p->line) return UHP_E_BAD;
            p->line[p->line_len++] = c;
            continue;
        }
        p->line[p->line_len] = 0;
        p->line_len = 0;
        uhp_result_t r = take_line(p);
        if (r != UHP_MORE) return r;
    }
    return p->state == S_DONE ? UHP_DONE : UHP_MORE;
}

uhp_result_t uhp_finish(uhp_t *p) {
    if (p->state == S_DONE) return UHP_DONE;
    if (p->state == S_BODY && p->until_close) { p->state = S_DONE; return UHP_DONE; }
    return UHP_E_BAD;
}

size_t uhr_write(char *out, size_t cap, const char *method, const char *host, const char *path, const char *anon,
                 size_t body_len) {
    int n = snprintf(out, cap,
                     "%s %s HTTP/1.1\r\nHost: %s\r\napikey: %s\r\nAuthorization: Bearer %s\r\n"
                     "Content-Type: application/json\r\nContent-Length: %zu\r\nConnection: keep-alive\r\n\r\n",
                     method, path, host, anon, anon, body_len);
    return n < 0 || (size_t)n >= cap ? 0 : (size_t)n;
}

// days since 1970-01-01 of a civil date (H. Hinnant's algorithm)
static long long days_from_civil(long long y, unsigned m, unsigned d) {
    y -= m <= 2;
    const long long era = (y >= 0 ? y : y - 399) / 400;
    const unsigned yoe = (unsigned)(y - era * 400);
    const unsigned doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1;
    const unsigned doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    return era * 146097 + (long long)doe - 719468;
}

long long uhp_http_date(const char *s) {
    static const char *months = "JanFebMarAprMayJunJulAugSepOctNovDec";
    char wd[4], mon[4], zone[4];
    int d, y, hh, mm, ss;
    if (!s || strlen(s) < 29 || s[3] != ',') return 0;
    if (sscanf(s, "%3s, %d %3s %d %d:%d:%d %3s", wd, &d, mon, &y, &hh, &mm, &ss, zone) != 8) return 0;
    if (strlen(wd) != 3 || strcmp(zone, "GMT") != 0) return 0;
    const char *at = strstr(months, mon);
    if (!at || strlen(mon) != 3 || (at - months) % 3) return 0;
    const unsigned m = (unsigned)((at - months) / 3 + 1);
    if (d < 1 || d > 31 || y < 1970 || hh < 0 || hh > 23 || mm < 0 || mm > 59 || ss < 0 || ss > 60) return 0;
    return uh_epoch(y, (int)m, d, hh, mm, ss);
}

long long uh_epoch(int year, int month, int day, int hour, int minute, int second) {
    return days_from_civil(year, (unsigned)month, (unsigned)day) * 86400LL + hour * 3600LL + minute * 60LL + second;
}

bool uh_split_url(const char *url, char *host, size_t hcap, char *path, size_t pcap) {
    static const char *scheme = "https://";
    if (!url || strncmp(url, scheme, strlen(scheme)) != 0 || hcap == 0 || pcap == 0) return false;
    const char *h = url + strlen(scheme);
    size_t hn = strcspn(h, ":/");
    if (hn == 0 || hn >= hcap) return false;
    memcpy(host, h, hn);
    host[hn] = 0;
    const char *rest = h + hn;
    if (*rest == ':') {
        char *end;
        long port = strtol(rest + 1, &end, 10);
        if (port != 443 || end == rest + 1) return false;
        rest = end;
    }
    size_t pn = strlen(rest);
    while (pn > 0 && rest[pn - 1] == '/') pn--;
    if (pn >= pcap) return false;
    memcpy(path, rest, pn);
    path[pn] = 0;
    return true;
}
