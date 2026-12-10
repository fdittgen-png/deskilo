// SPDX-License-Identifier: AGPL-3.0-or-later
// #4466 prov_setup_test (main/prov_setup.c, main/prov_pop.c, main/cfg.c): what the app hands a board over its setup link
// is taken only whole and valid (the server rule, the key's characters, a connection code, a language the board speaks);
// a refused one keeps nothing. The kept setup makes the board set up, its use chosen in the app, with the code kept until
// the board forgets it. The link's proof is 12 symbols without 0, 1, i, l or o, a new one for new random bytes.
// Run: ./run.sh (exit 0 = all passed).
#include <stdio.h>
#include <string.h>
#include "cfg.h"
#include "prov_pop.h"
#include "prov_setup.h"

void nvs_host_erase(void);

static int failed, passed;
#define CHECK(cond, what) do { if (cond) passed++; else { failed++; printf("FAIL %s:%d %s\n", __FILE__, __LINE__, what); } } while (0)

static const char *KEY = "sb_publishable_0123456789abcdefABCDEF";

static ps_verdict_t parse(const char *json, prov_setup_t *out) { return prov_setup_parse(json, strlen(json), out); }

int main(void) {
    prov_setup_t s;
    char json[512];
    // the codes the board's own rule takes (enroll.h): one is made from the parser's normal form
    char normal[ENROLL_CODE_LEN + 1];
    const char *code_in = NULL;
    static const char *const tries[] = {"ABCD-EFGH-JKMN", "ABCDEFGHJKMN", "abcd-efgh-jkmn", "2345-6789-ABCD", "23456789ABCD"};
    for (unsigned i = 0; i < sizeof tries / sizeof *tries && !code_in; i++)
        if (enroll_code_normal(tries[i], normal)) code_in = tries[i];
    CHECK(code_in != NULL, "a connection code the board's rule takes");
    if (!code_in) { printf("prov_setup_test: %d passed, %d failed\n", passed, failed); return 1; }
    snprintf(json, sizeof json, "{\"url\":\"https://abcdefghijklmnop.supabase.co\",\"anon\":\"%s\",\"code\":\"%s\",\"lang\":\"fr\"}",
             KEY, code_in);
    CHECK(parse(json, &s) == PS_OK && !strcmp(s.url, "https://abcdefghijklmnop.supabase.co") && !strcmp(s.anon, KEY) &&
          !strcmp(s.code, normal) && !strcmp(s.lang, "fr"), "a whole setup is read, the code in the server's form");
    snprintf(json, sizeof json, "{\"url\":\"https://abcdefghijklmnop.supabase.co\",\"anon\":\"%s\",\"code\":\"%s\"}", KEY, code_in);
    CHECK(parse(json, &s) == PS_OK && s.lang[0] == 0, "without a language the board keeps its own");

    snprintf(json, sizeof json, "{\"url\":\"http://abcdefghijklmnop.supabase.co\",\"anon\":\"%s\",\"code\":\"%s\"}", KEY, code_in);
    CHECK(parse(json, &s) == PS_URL && s.url[0] == 0 && s.anon[0] == 0, "a server that is not https is refused, nothing kept");
    snprintf(json, sizeof json, "{\"url\":\"https://abcdefghijklmnop.supabase.co\",\"anon\":\"key with spaces and more\",\"code\":\"%s\"}", code_in);
    CHECK(parse(json, &s) == PS_KEY, "a key with other characters is refused");
    snprintf(json, sizeof json, "{\"url\":\"https://abcdefghijklmnop.supabase.co\",\"anon\":\"short\",\"code\":\"%s\"}", code_in);
    CHECK(parse(json, &s) == PS_KEY, "a key too short is refused");
    snprintf(json, sizeof json, "{\"url\":\"https://abcdefghijklmnop.supabase.co\",\"anon\":\"%s\",\"code\":\"NOT-A-CODE\"}", KEY);
    CHECK(parse(json, &s) == PS_CODE && s.code[0] == 0, "a code that is not a connection code is refused");
    snprintf(json, sizeof json, "{\"url\":\"https://abcdefghijklmnop.supabase.co\",\"anon\":\"%s\",\"code\":\"%s\",\"lang\":\"nl\"}", KEY, code_in);
    CHECK(parse(json, &s) == PS_LANG, "a language the board does not speak is refused");
    CHECK(parse("{\"url\":1}", &s) == PS_URL, "a field of another type is refused");
    CHECK(parse("not json", &s) == PS_UNREADABLE, "text that is not JSON is unreadable");
    CHECK(prov_setup_parse("{\"url\"", 3, &s) == PS_UNREADABLE, "only the bytes given are read");

    // kept: the board is set up with its use chosen in the app; the code is kept until it is forgotten
    nvs_host_erase();
    wifi_net_t net = {.ssid = "Site", .pass = "a password"};
    snprintf(json, sizeof json, "{\"url\":\"https://abcdefghijklmnop.supabase.co\",\"anon\":\"%s\",\"code\":\"%s\",\"lang\":\"de\"}", KEY, code_in);
    parse(json, &s);
    CHECK(cfg_save_setup(&net, s.url, s.anon, s.lang, s.code) == ESP_OK, "the setup is kept");
    CHECK(cfg_load() == ESP_OK && cfg_complete() && !strcmp(g_cfg.role, "auto") && g_cfg.n_nets == 1 &&
          !strcmp(g_cfg.nets[0].ssid, "Site") && !strcmp(g_cfg.lang, "de"), "the board starts set up, its use chosen in the app");
    char kept[ENROLL_CODE_LEN + 1];
    CHECK(cfg_setup_code(kept, sizeof kept) && !strcmp(kept, s.code), "the code is kept for the board to present");
    CHECK(cfg_setup_code(kept, sizeof kept), "and still there until the board forgets it");
    cfg_forget_setup_code();
    CHECK(!cfg_setup_code(kept, sizeof kept) && kept[0] == 0, "forgotten once presented");

    // the link's proof
    char a[PROV_POP_LEN + 1], b[PROV_POP_LEN + 1];
    const uint8_t r1[8] = {1, 2, 3, 4, 5, 6, 7, 8}, r2[8] = {1, 2, 3, 4, 5, 6, 7, 9};
    prov_pop_make(r1, a);
    prov_pop_make(r2, b);
    CHECK(strlen(a) == PROV_POP_LEN && strcmp(a, b) != 0, "12 symbols, another for other bytes");
    CHECK(strpbrk(a, "01ilo") == NULL && strpbrk(b, "01ilo") == NULL, "never 0, 1, i, l or o");
    const uint8_t ones[8] = {255, 255, 255, 255, 255, 255, 255, 255};
    prov_pop_make(ones, a);
    CHECK(strlen(a) == PROV_POP_LEN && strpbrk(a, "01ilo") == NULL, "the largest bytes too");

    printf("prov_setup_test: %d passed, %d failed\n", passed, failed);
    return failed ? 1 : 0;
}
