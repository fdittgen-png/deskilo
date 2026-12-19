// SPDX-License-Identifier: AGPL-3.0-or-later
// #4457 (E06) -- the till's session on the board (session.h): its states, the change it keeps before sending, what an
// answer proves, and the guard a board's setup keeps while something is kept.
#include "session.h"
#include <stdarg.h>
#include <stdio.h>
#include <string.h>
#include "cJSON.h"

static void put(char *d, size_t cap, const char *s) { snprintf(d, cap, "%s", s ? s : ""); }

static bool uuid_shape(const char *s) {
    if (strlen(s) != 36) return false;
    for (int i = 0; i < 36; i++) {
        char c = s[i];
        bool dash = i == 8 || i == 13 || i == 18 || i == 23;
        if (dash ? c != '-' : !((c >= '0' && c <= '9') || (c >= 'a' && c <= 'f'))) return false;
    }
    return true;
}
static bool code_shape(const char *s) {   // a reason's code: [a-z0-9_]{1,40}
    size_t n = strlen(s);
    if (n < 1 || n > 40) return false;
    for (size_t i = 0; i < n; i++) if (!((s[i] >= 'a' && s[i] <= 'z') || (s[i] >= '0' && s[i] <= '9') || s[i] == '_')) return false;
    return true;
}

// A decimal string or an integral JSON number as minor units, within [0, SESSION_MAX_AMOUNT].
static bool minor_of(const cJSON *v, int64_t *out) {
    if (cJSON_IsString(v)) {
        const char *p = v->valuestring;
        bool neg = *p == '-';
        if (neg) p++;
        if (!*p || strlen(p) > 12) return false;
        int64_t n = 0;
        for (; *p; p++) { if (*p < '0' || *p > '9') return false; n = n * 10 + (*p - '0'); }
        *out = neg ? -n : n;
        return true;
    }
    if (cJSON_IsNumber(v) && v->valuedouble == (double)(int64_t)v->valuedouble
        && v->valuedouble >= -(double)SESSION_MAX_AMOUNT && v->valuedouble <= (double)SESSION_MAX_AMOUNT) {
        *out = (int64_t)v->valuedouble;
        return true;
    }
    return false;
}
static void str_of(char *d, size_t cap, const cJSON *o, const char *key) {
    const cJSON *v = cJSON_GetObjectItemCaseSensitive(o, key);
    put(d, cap, cJSON_IsString(v) ? v->valuestring : "");
}

void session_init(session_t *s) { memset(s, 0, sizeof *s); s->state = SS_LOADING; }

void session_restore(session_t *s, const session_attempt_t *kept) {
    s->state = SS_UNCERTAIN;
    s->action = kept->action;
}

bool session_read_till(const char *json, session_till_t *out) {
    cJSON *j = cJSON_Parse(json);
    if (!cJSON_IsObject(j)) { cJSON_Delete(j); return false; }
    memset(out, 0, sizeof *out);
    const cJSON *blind = cJSON_GetObjectItemCaseSensitive(j, "blind_count"), *by = cJSON_GetObjectItemCaseSensitive(j, "by_denomination");
    out->blind = !cJSON_IsFalse(blind);   // anything but an explicit false is blind: the expected cash is never shown by mistake
    out->by_den = cJSON_IsTrue(by);
    str_of(out->currency, sizeof out->currency, j, "currency");
    str_of(out->business_date, sizeof out->business_date, j, "business_date");
    const cJSON *d;
    cJSON_ArrayForEach(d, cJSON_GetObjectItemCaseSensitive(j, "denominations")) {
        int64_t v = 0;
        if (out->n_den < SESSION_MAX_DEN && minor_of(d, &v) && v > 0 && v <= 999999999) out->den[out->n_den++] = v;
    }
    const cJSON *r;
    cJSON_ArrayForEach(r, cJSON_GetObjectItemCaseSensitive(j, "reasons")) {
        if (out->n_reasons >= SESSION_MAX_REASONS) break;
        session_reason_t *x = &out->reasons[out->n_reasons];
        memset(x, 0, sizeof *x);
        str_of(x->code, sizeof x->code, r, "code");
        str_of(x->name, sizeof x->name, r, "name");
        const cJSON *p;
        cJSON_ArrayForEach(p, cJSON_GetObjectItemCaseSensitive(r, "processes")) {
            if (!cJSON_IsString(p)) continue;
            if (!strcmp(p->valuestring, "paid_in")) x->uses |= SR_PAID_IN;
            else if (!strcmp(p->valuestring, "paid_out")) x->uses |= SR_PAID_OUT;
            else if (!strcmp(p->valuestring, "count_difference")) x->uses |= SR_DIFFERENCE;
        }
        if (code_shape(x->code) && x->uses) out->n_reasons++;
    }
    const cJSON *sess = cJSON_GetObjectItemCaseSensitive(j, "session");
    bool ok = strlen(out->currency) == 3;
    if (cJSON_IsObject(sess)) {
        str_of(out->session_id, sizeof out->session_id, sess, "id");
        out->open = uuid_shape(out->session_id) && minor_of(cJSON_GetObjectItemCaseSensitive(sess, "float_minor"), &out->float_minor);
        ok = ok && out->open;
    } else ok = ok && cJSON_IsNull(sess);
    cJSON_Delete(j);
    return ok;
}

void session_loaded(session_t *s, const session_till_t *t, bool has_attempt) {
    s->till = *t;
    s->has_expected = false;
    if (has_attempt) { s->state = SS_UNCERTAIN; return; }   // the kept change is settled first
    s->state = t->open ? SS_OPEN : SS_CLOSED;
    s->needs_reason = false;
}

bool session_busy(const session_t *s) {
    return s->state == SS_LOADING || s->state == SS_PENDING_OPEN || s->state == SS_PENDING_ENTRY || s->state == SS_PENDING_CLOSE
        || s->state == SS_UNCERTAIN;
}

int64_t session_den_total(const session_den_t *den, int n) {
    int64_t t = 0;
    for (int i = 0; i < n; i++) {
        if (den[i].value <= 0 || den[i].value > 999999999 || den[i].count < 0 || den[i].count > SESSION_MAX_PIECES) return -1;
        t += den[i].value * den[i].count;
    }
    return t;
}

// A count by denomination of the till's own values, adding up to [amount]; a total when the till is not counted so.
static bool count_ok(const session_till_t *t, const session_form_t *f) {
    if (f->amount_minor < 0 || f->amount_minor > SESSION_MAX_AMOUNT || f->n_den > SESSION_MAX_DEN) return false;
    if (!t->by_den) return f->n_den == 0;
    for (int i = 0; i < f->n_den; i++) {
        bool carried = false;
        for (int k = 0; k < t->n_den; k++) carried |= t->den[k] == f->den[i].value;
        if (!carried) return false;
    }
    return session_den_total(f->den, f->n_den) == f->amount_minor;
}
static bool reason_ok(const session_till_t *t, const char *code, uint8_t use) {
    for (int i = 0; i < t->n_reasons; i++) if (!strcmp(t->reasons[i].code, code) && (t->reasons[i].uses & use)) return true;
    return false;
}
static void begin(session_attempt_t *a, session_action_t action, const char *request_id, const char *workspace) {
    memset(a, 0, sizeof *a);
    a->action = action;
    put(a->request_id, sizeof a->request_id, request_id);
    put(a->workspace, sizeof a->workspace, workspace);
}
static void copy_den(session_attempt_t *a, const session_form_t *f) {
    a->n_den = f->n_den;
    memcpy(a->den, f->den, sizeof a->den[0] * f->n_den);
}

session_err_t session_begin_open(session_t *s, const session_form_t *f, const char *request_id, const char *workspace, session_attempt_t *a) {
    if (s->state != SS_CLOSED && s->state != SS_CLOSED_CONFIRMED) return SE_STATE;
    if (!uuid_shape(request_id) || !count_ok(&s->till, f)) return SE_SHAPE;
    begin(a, SA_OPEN, request_id, workspace);
    a->amount_minor = f->amount_minor;
    copy_den(a, f);
    s->state = SS_PENDING_OPEN;
    s->action = SA_OPEN;
    s->has_day = false;
    return SE_OK;
}

session_err_t session_begin_entry(session_t *s, const session_form_t *f, const char *request_id, const char *workspace, session_attempt_t *a) {
    if (s->state != SS_OPEN) return SE_STATE;
    bool in = !strcmp(f->kind, "paid_in"), out = !strcmp(f->kind, "paid_out");
    if (!uuid_shape(request_id) || (!in && !out) || f->amount_minor <= 0 || f->amount_minor > SESSION_MAX_AMOUNT) return SE_SHAPE;
    if (!reason_ok(&s->till, f->reason, in ? SR_PAID_IN : SR_PAID_OUT)) return SE_REASON;
    begin(a, SA_ENTRY, request_id, workspace);
    put(a->session_id, sizeof a->session_id, s->till.session_id);
    put(a->kind, sizeof a->kind, f->kind);
    put(a->reason, sizeof a->reason, f->reason);
    a->amount_minor = f->amount_minor;
    s->state = SS_PENDING_ENTRY;
    s->action = SA_ENTRY;
    return SE_OK;
}

session_err_t session_begin_close(session_t *s, const session_form_t *f, bool payment_kept, const char *request_id,
                                  const char *workspace, session_attempt_t *a) {
    if (s->state != SS_OPEN) return SE_STATE;
    if (payment_kept) return SE_PAYMENT;   // a sale's payment not settled stays in this session: it is settled first
    if (!uuid_shape(request_id) || !count_ok(&s->till, f)) return SE_SHAPE;
    if (f->reason[0] ? !reason_ok(&s->till, f->reason, SR_DIFFERENCE) : s->needs_reason) return SE_REASON;
    begin(a, SA_CLOSE, request_id, workspace);
    put(a->session_id, sizeof a->session_id, s->till.session_id);
    put(a->reason, sizeof a->reason, f->reason);
    a->amount_minor = f->amount_minor;
    copy_den(a, f);
    s->state = SS_PENDING_CLOSE;
    s->action = SA_CLOSE;
    return SE_OK;
}

session_err_t session_begin_day(session_t *s, const char *request_id, const char *workspace, session_attempt_t *a) {
    if (s->state != SS_CLOSED && s->state != SS_CLOSED_CONFIRMED) return SE_STATE;
    if (!uuid_shape(request_id) || strlen(s->till.business_date) != 10) return SE_SHAPE;
    begin(a, SA_DAY, request_id, workspace);
    put(a->business_date, sizeof a->business_date, s->till.business_date);
    s->state = SS_PENDING_CLOSE;
    s->action = SA_DAY;
    return SE_OK;
}

void session_not_kept(session_t *s) {
    put(s->refusal, sizeof s->refusal, "storage");
    s->state = SS_REFUSED;   // acknowledged, the summary again: nothing was sent
}

const char *session_op(const session_attempt_t *a) {
    switch (a->action) {
        case SA_OPEN: return "session_open";
        case SA_ENTRY: return "cash_entry";
        case SA_CLOSE: return "session_close";
        case SA_DAY: return "day_close";
        default: return "";
    }
}

// Appends to [out] within [cap]; false (and [out] unchanged past [*n]) when it does not fit whole.
static bool add(char *out, int cap, int *n, const char *fmt, ...) __attribute__((format(printf, 4, 5)));
static bool add(char *out, int cap, int *n, const char *fmt, ...) {
    if (*n < 0 || *n >= cap) return false;
    va_list ap;
    va_start(ap, fmt);
    int w = vsnprintf(out + *n, (size_t)(cap - *n), fmt, ap);
    va_end(ap);
    if (w < 0 || w >= cap - *n) { out[*n] = 0; *n = -1; return false; }
    *n += w;
    return true;
}
static void add_den(char *out, int cap, int *n, const session_attempt_t *a) {
    if (a->n_den == 0) return;
    add(out, cap, n, ",\"denominations\":{");
    for (int i = 0; i < a->n_den; i++) add(out, cap, n, "%s\"%lld\":%ld", i ? "," : "", (long long)a->den[i].value, (long)a->den[i].count);
    add(out, cap, n, "}");
}

int session_args(const session_attempt_t *a, char *out, int cap) {
    int n = 0;
    if (cap <= 0) return -1;
    out[0] = 0;
    // every value is a uuid, a code of [a-z0-9_], a day or a number: nothing here needs escaping
    add(out, cap, &n, "{\"request_id\":\"%s\"", a->request_id);
    switch (a->action) {
        case SA_OPEN:
            add(out, cap, &n, ",\"float_minor\":%lld", (long long)a->amount_minor);
            add_den(out, cap, &n, a);
            break;
        case SA_ENTRY:
            add(out, cap, &n, ",\"session_id\":\"%s\",\"kind\":\"%s\",\"amount_minor\":%lld,\"reason\":\"%s\"", a->session_id, a->kind,
                (long long)a->amount_minor, a->reason);
            break;
        case SA_CLOSE:
            add(out, cap, &n, ",\"session_id\":\"%s\",\"counted_minor\":%lld", a->session_id, (long long)a->amount_minor);
            add_den(out, cap, &n, a);
            if (a->reason[0]) add(out, cap, &n, ",\"difference_reason\":\"%s\"", a->reason);
            break;
        case SA_DAY:
            add(out, cap, &n, ",\"business_date\":\"%s\"", a->business_date);
            break;
        default:
            return -1;
    }
    add(out, cap, &n, "}");
    return n;
}

session_outcome_t session_classify(int status, const char *body, const session_attempt_t *a, char *why, int why_cap) {
    if (why_cap > 0) why[0] = 0;
    cJSON *j = body ? cJSON_Parse(body) : NULL;
    session_outcome_t o = SO_UNCERTAIN;
    if (status == 200 && cJSON_IsObject(j)) {
        const cJSON *scope = cJSON_GetObjectItemCaseSensitive(j, "scope");
        const cJSON *req = cJSON_GetObjectItemCaseSensitive(scope, "request_id");
        if (cJSON_IsString(req) && !strcmp(req->valuestring, a->request_id)) o = SO_DONE;
        else snprintf(why, why_cap, "scope");
    } else if (status == 400 && cJSON_IsObject(j)) {
        const cJSON *code = cJSON_GetObjectItemCaseSensitive(j, "code"), *details = cJSON_GetObjectItemCaseSensitive(j, "details");
        if (cJSON_IsString(code)) {
            cJSON *d = cJSON_IsString(details) ? cJSON_Parse(details->valuestring) : NULL;
            const cJSON *reason = cJSON_GetObjectItemCaseSensitive(d, "reason");
            snprintf(why, why_cap, "%.8s%s%.38s", code->valuestring, cJSON_IsString(reason) ? " " : "", cJSON_IsString(reason) ? reason->valuestring : "");
            cJSON_Delete(d);
            o = SO_REFUSED;
        }
    } else if (status == 401) {
        snprintf(why, why_cap, "lease");   // the lease ended before the database: sent again once a cashier takes the board
    }
    cJSON_Delete(j);
    return o;
}

void session_answer(session_t *s, const session_attempt_t *a, session_outcome_t o, const char *text) {
    const char *body = text ? text : "";
    s->action = a->action;
    if (o == SO_UNCERTAIN) { s->state = SS_UNCERTAIN; return; }
    if (o == SO_REFUSED) {
        put(s->refusal, sizeof s->refusal, body);
        s->needs_reason = a->action == SA_CLOSE && strstr(body, "difference_reason") != NULL;
        if (s->needs_reason) { s->state = SS_OPEN; return; }
        // the till moved meanwhile (opened elsewhere, closed elsewhere): read again before anything else
        bool moved = strstr(body, "already_open") || strstr(body, "closed") || strstr(body, "session_unknown");
        s->state = moved ? SS_LOADING : SS_REFUSED;
        return;
    }
    cJSON *j = cJSON_Parse(body);
    s->refusal[0] = 0;
    s->needs_reason = false;
    s->has_expected = false;
    int64_t v = 0;
    switch (a->action) {
        case SA_OPEN:
            str_of(s->till.session_id, sizeof s->till.session_id, j, "session_id");
            s->till.open = true;
            s->till.float_minor = a->amount_minor;
            s->state = SS_OPEN;
            break;
        case SA_ENTRY:
            s->state = SS_OPEN;
            break;
        case SA_CLOSE:
            s->counted_minor = a->amount_minor;
            s->closed_expected_minor = minor_of(cJSON_GetObjectItemCaseSensitive(j, "expected_minor"), &v) ? v : 0;
            s->difference_minor = minor_of(cJSON_GetObjectItemCaseSensitive(j, "difference_minor"), &v) ? v : 0;
            s->till.open = false;
            s->till.session_id[0] = 0;
            s->state = SS_CLOSED_CONFIRMED;
            break;
        case SA_DAY:
            s->has_day = true;
            str_of(s->day_number, sizeof s->day_number, j, "number");
            s->day_sessions = minor_of(cJSON_GetObjectItemCaseSensitive(j, "sessions"), &v) ? (int)v : 0;
            s->day_sales_minor = minor_of(cJSON_GetObjectItemCaseSensitive(j, "sales_total_minor"), &v) ? v : 0;
            s->day_differences_minor = minor_of(cJSON_GetObjectItemCaseSensitive(j, "differences_minor"), &v) ? v : 0;
            s->state = SS_CLOSED;
            break;
        default:
            break;
    }
    cJSON_Delete(j);
}

bool session_retry(session_t *s, bool has_attempt) {
    if (s->state != SS_UNCERTAIN || !has_attempt) return false;
    s->state = s->action == SA_OPEN ? SS_PENDING_OPEN : s->action == SA_ENTRY ? SS_PENDING_ENTRY : SS_PENDING_CLOSE;
    return true;
}

void session_ack(session_t *s) {
    if (s->state == SS_REFUSED || s->state == SS_CLOSED_CONFIRMED) s->state = s->till.open ? SS_OPEN : SS_CLOSED;
    s->refusal[0] = 0;
}

bool session_read_expected(const char *json, int64_t *out) {
    cJSON *j = cJSON_Parse(json);
    bool ok = cJSON_IsObject(j) && minor_of(cJSON_GetObjectItemCaseSensitive(j, "expected_minor"), out);
    cJSON_Delete(j);
    return ok;
}

void session_expected(session_t *s, bool known, int64_t expected_minor) {
    s->has_expected = known;
    s->expected_minor = known ? expected_minor : 0;
}

// ---- the kept change: "SES1", the change, its FNV-1a checksum ----
static uint32_t fnv(const uint8_t *p, size_t n) {
    uint32_t h = 2166136261u;
    for (size_t i = 0; i < n; i++) { h ^= p[i]; h *= 16777619u; }
    return h;
}
static bool terminated(const char *s, size_t cap) { return memchr(s, 0, cap) != NULL; }

int session_attempt_encode(const session_attempt_t *a, uint8_t *out, size_t cap) {
    if (cap < (size_t)SESSION_BLOB) return -1;
    memcpy(out, "SES1", 4);
    memcpy(out + 4, a, sizeof *a);
    uint32_t h = fnv(out + 4, sizeof *a);
    memcpy(out + 4 + sizeof *a, &h, 4);
    return SESSION_BLOB;
}

bool session_attempt_decode(const uint8_t *blob, size_t n, session_attempt_t *out) {
    if (n != (size_t)SESSION_BLOB || memcmp(blob, "SES1", 4) != 0) return false;
    uint32_t h;
    memcpy(&h, blob + 4 + sizeof *out, 4);
    if (h != fnv(blob + 4, sizeof *out)) return false;
    session_attempt_t a;
    memcpy(&a, blob + 4, sizeof a);
    if (a.action < SA_OPEN || a.action > SA_DAY || a.n_den > SESSION_MAX_DEN) return false;
    if (!terminated(a.request_id, sizeof a.request_id) || !terminated(a.session_id, sizeof a.session_id) || !terminated(a.kind, sizeof a.kind)
        || !terminated(a.reason, sizeof a.reason) || !terminated(a.business_date, sizeof a.business_date)
        || !terminated(a.workspace, sizeof a.workspace) || !uuid_shape(a.request_id)) return false;
    *out = a;
    return true;
}

till_guard_why_t till_guard(const till_guard_t *g) {
    if (g->payment_kept) return TG_PAYMENT;
    if (g->session_change_kept) return TG_SESSION_CHANGE;
    if (g->unsent > 0) return TG_UNSENT;
    if (g->session_open) return TG_SESSION_OPEN;
    return TG_NONE;
}
