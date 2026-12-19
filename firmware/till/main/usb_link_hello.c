// SPDX-License-Identifier: AGPL-3.0-or-later
#include "usb_link_hello.h"

#include <stdio.h>
#include <string.h>

#define VALUE_MAX 40   // the longest value a hello carries (an id is 36)

static bool plain(const char *v) {
    if (!v || !v[0] || strlen(v) > VALUE_MAX) return false;
    for (const char *c = v; *c; c++) {
        bool ok = (*c >= 'a' && *c <= 'z') || (*c >= 'A' && *c <= 'Z') || (*c >= '0' && *c <= '9') || *c == '.' || *c == '_' || *c == '-';
        if (!ok) return false;
    }
    return true;
}

size_t ulh_write(const ulh_t *h, char *out, size_t cap) {
    if (!h || !out || cap == 0 || !plain(h->id)) return 0;
    size_t n = 0;
    int w = snprintf(out, cap, "{\"id\":\"%s\"", h->id);
    if (w < 0 || (size_t)w >= cap) return 0;
    n = (size_t)w;
    if (plain(h->fw)) {
        w = snprintf(out + n, cap - n, ",\"fw\":\"%s\"", h->fw);
        if (w < 0 || (size_t)w >= cap - n) return 0;
        n += (size_t)w;
    }
    if (plain(h->link)) {
        w = snprintf(out + n, cap - n, ",\"link\":\"%s\"", h->link);
        if (w < 0 || (size_t)w >= cap - n) return 0;
        n += (size_t)w;
    }
    if (plain(h->role)) {
        w = snprintf(out + n, cap - n, ",\"ready\":{\"role\":\"%s\",\"rev\":%d}", h->role, h->rev < 0 ? 0 : h->rev);
        if (w < 0 || (size_t)w >= cap - n) return 0;
        n += (size_t)w;
    }
    if (n + 2 > cap) return 0;
    out[n++] = '}';
    out[n] = 0;
    return n;
}

const char *ulh_link_name(link_t link) {
    switch (link) {
        case LINK_PENDING: return "pending";
        case LINK_ASKING: return "asking";
        case LINK_SELLING: return "selling";
        case LINK_ENROLL:
        default: return "enroll";
    }
}
