// SPDX-License-Identifier: AGPL-3.0-or-later
// #4519 host tests of the cashier's lease token (main/lease.c):
//   made         -- 64 hex from the random bytes, and the hash the server is given is SHA-256 of those 64 characters
//   anew         -- each request for a cashier has a token of its own; a forgotten lease holds nothing
//   memory_only  -- making a lease writes nothing to flash and traces nothing
//   nowhere_else -- in the board's sources the token is presented to `command` only: no trace, log or flash write names it
// Run: ./run.sh <firmware/till/main> (exit 0 = all passed).
#include <dirent.h>
#include <stdio.h>
#include <string.h>
#include "lease.h"
#include "mbedtls/sha256.h"
#include "nvs.h"
#include "trace.h"

static int failed, passed;
#define CHECK(cond, what) do { if (cond) passed++; else { failed++; printf("FAIL %s:%d %s\n", __FILE__, __LINE__, what); } } while (0)

static int is_hex(const char *s, int n) {
    for (int i = 0; i < n; i++) if (!((s[i] >= '0' && s[i] <= '9') || (s[i] >= 'a' && s[i] <= 'f'))) return 0;
    return s[n] == 0;
}

static void made(void) {
    unsigned char raw[32], h[32];
    for (int i = 0; i < 32; i++) raw[i] = (unsigned char)(i * 7 + 1);
    lease_t l;
    lease_new(&l, raw);
    CHECK(is_hex(l.token, 64) && !strncmp(l.token, "01080f", 6), "the token is the 32 bytes as 64 lower-case hex");
    mbedtls_sha256((const unsigned char *)l.token, 64, h, 0);
    char hex[65];
    for (int i = 0; i < 32; i++) snprintf(hex + 2 * i, 3, "%02x", h[i]);
    CHECK(!strcmp(hex, l.hash), "the hash is SHA-256 of the token's 64 characters");
}

static void anew(void) {
    unsigned char a[32] = {1}, b[32] = {2};
    lease_t la, lb;
    lease_new(&la, a);
    lease_new(&lb, b);
    CHECK(strcmp(la.token, lb.token) && strcmp(la.hash, lb.hash), "another request, another token");
    lease_forget(&la);
    CHECK(!la.token[0] && !la.hash[0], "a forgotten lease holds nothing");
}

static void memory_only(void) {
    unsigned char raw[32] = {9, 9, 9};
    int writes = nvs_host_writes();
    uint32_t traced = trace_version();
    lease_t l;
    lease_new(&l, raw);
    CHECK(nvs_host_writes() == writes && !nvs_host_holds(l.token), "the token is not written to flash");
    CHECK(trace_version() == traced, "and not traced");
}

// A line of the board's sources that names the token and writes it somewhere other than memory.
static int leaks(const char *line) {
    if (!strstr(line, "s_lease") && !strstr(line, "->token") && !strstr(line, ".token")) return 0;
    if (strstr(line, "put_str(b, \"lease_token\", s_lease.token)")) return 0;   // presented to `command`, over TLS
    const char *bad[] = {"trace(", "ESP_LOG", "nvs_set", "printf(", "puts("};
    for (unsigned i = 0; i < sizeof bad / sizeof *bad; i++) {
        const char *at = strstr(line, bad[i]);
        if (at && !(bad[i][0] == 'p' && at > line && at[-1] == 'n')) return 1;   // snprintf into memory is not a write out
    }
    return 0;
}

static void nowhere_else(const char *dir) {
    DIR *d = opendir(dir);
    CHECK(d != NULL, "the board's sources are read");
    if (!d) return;
    int files = 0, named = 0;
    struct dirent *e;
    char path[512], line[1024];
    while ((e = readdir(d))) {
        size_t n = strlen(e->d_name);
        if (n < 3 || strcmp(e->d_name + n - 2, ".c")) continue;
        snprintf(path, sizeof path, "%s/%s", dir, e->d_name);
        FILE *f = fopen(path, "r");
        if (!f) continue;
        files++;
        for (int no = 1; fgets(line, sizeof line, f); no++) {
            if (strstr(line, "s_lease")) named++;
            if (leaks(line)) { failed++; printf("FAIL %s:%d writes the lease token out: %s", e->d_name, no, line); }
        }
        fclose(f);
    }
    closedir(d);
    CHECK(files > 10 && named >= 3, "the sources that hold the lease were read");
}

int main(int argc, char **argv) {
    made();
    anew();
    memory_only();
    nowhere_else(argc > 1 ? argv[1] : "../../main");
    printf("lease: %d passed, %d failed\n", passed, failed);
    return failed ? 1 : 0;
}
