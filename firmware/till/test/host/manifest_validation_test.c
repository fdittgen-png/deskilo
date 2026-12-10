// SPDX-License-Identifier: AGPL-3.0-or-later
// #4460 manifest_validation_test (components/ota/update_manifest.c): a compatible manifest is accepted; a wrong target,
// size or hash, an unknown key, an expired or replayed policy, a downgrade, a version below the minimum, another protocol
// or journal, and an image larger than the slot are refused, each by its own reason.
// Run: ./run.sh (exit 0 = all passed).
#include <stdio.h>
#include <string.h>
#include "update_manifest.h"

static int failed, passed;
#define CHECK(cond, what) do { if (cond) passed++; else { failed++; printf("FAIL %s:%d %s\n", __FILE__, __LINE__, what); } } while (0)

static const char *const keys[] = {"deskilo-dev-1", "deskilo-rel-1", NULL};
static update_board_t board(void) {
    return (update_board_t){.profile = "lcdwiki_e32r40t_v1", .chip = "esp32", .ver = {1, 4, 0}, .protocol = 1,
                            .journal_schema = 2, .slot_size = 0x180000, .last_policy_seq = 7, .now = 1765000000, .keys = keys};
}

// The manifest a release of 1.5.0 for the E32R40T would carry, with one field replaced by [key]=[value] (raw JSON).
static void manifest(char *out, size_t cap, const char *key, const char *value) {
    const char *names[] = {"version", "min_version", "source_commit", "profile", "chip", "image_size", "image_sha256", "url",
                           "protocol_min", "protocol_max", "journal_schema", "journal_read_min", "key_id", "policy_seq", "expires"};
    const char *values[] = {"\"1.5.0\"", "\"1.2.0\"", "\"1cf8592cede61f1b7bb8329a610ac2b847c57b60\"", "\"lcdwiki_e32r40t_v1\"",
                            "\"esp32\"", "1400000", "\"9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08\"",
                            "\"https://releases.example/till/1.5.0/e32r40t.bin\"", "1", "1", "2", "1", "\"deskilo-rel-1\"", "8",
                            "1767000000"};
    size_t n = snprintf(out, cap, "{");
    for (unsigned i = 0; i < sizeof names / sizeof *names; i++) {
        const char *v = key && !strcmp(key, names[i]) ? value : values[i];
        if (!v) continue;   // a field left out
        n += snprintf(out + n, cap - n, "%s\"%s\": %s", n > 1 ? ", " : "", names[i], v);
    }
    snprintf(out + n, cap - n, "}");
}

static um_verdict_t verdict(const char *key, const char *value) {
    char json[1024];
    update_manifest_t m;
    manifest(json, sizeof json, key, value);
    if (!update_manifest_parse(json, &m)) return UM_UNREADABLE;
    update_board_t b = board();
    return update_manifest_check(&m, &b);
}

static void accepted(void) {
    char json[1024];
    update_manifest_t m;
    manifest(json, sizeof json, NULL, NULL);
    CHECK(update_manifest_parse(json, &m), "a compatible manifest is read");
    CHECK(m.ver[1] == 5 && m.image_size == 1400000 && !strcmp(m.key_id, "deskilo-rel-1"), "every field as given");
    update_board_t b = board();
    CHECK(update_manifest_check(&m, &b) == UM_OK, "and accepted");
    CHECK(update_manifest_journal_same(&m, &b), "it writes the records the running image reads");
}

static void unreadable(void) {
    CHECK(verdict("version", NULL) == UM_UNREADABLE, "a missing version");
    CHECK(verdict("version", "\"1.5\"") == UM_UNREADABLE, "a version that is not major.minor.patch");
    CHECK(verdict("image_sha256", "\"9F86\"") == UM_UNREADABLE, "a hash that is not 64 lower-case hex");
    CHECK(verdict("source_commit", "\"main\"") == UM_UNREADABLE, "a source that is not a commit");
    CHECK(verdict("url", "\"http://releases.example/x.bin\"") == UM_UNREADABLE, "a download that is not https");
    CHECK(verdict("image_size", "0") == UM_UNREADABLE && verdict("image_size", "1.5") == UM_UNREADABLE, "a size that is no length");
    CHECK(verdict("image_size", "1e400") == UM_UNREADABLE && verdict("expires", "-1e400") == UM_UNREADABLE,
          "a number outside every range is refused");
    CHECK(verdict("protocol_max", "0") == UM_UNREADABLE, "a protocol range that ends before it starts");
    CHECK(verdict("journal_read_min", "3") == UM_UNREADABLE, "a journal read newer than the one written");
    update_manifest_t m;
    CHECK(!update_manifest_parse("[1, 2]", &m) && !update_manifest_parse("not json", &m), "anything but an object");
}

static void refused(void) {
    CHECK(verdict("profile", "\"ideaspark_st7789_v1\"") == UM_WRONG_PROFILE, "another board's image");
    CHECK(verdict("chip", "\"esp32p4\"") == UM_WRONG_CHIP, "another chip's image");
    CHECK(verdict("key_id", "\"someone-else\"") == UM_UNKNOWN_KEY, "a key the board does not pin");
    CHECK(verdict("expires", "1765000000") == UM_EXPIRED, "an expired policy (its end is now)");
    CHECK(verdict("policy_seq", "6") == UM_REPLAY, "an older policy than the board took: a replay");
    CHECK(verdict("policy_seq", "7") == UM_OK, "the policy the board took is offered again");
    CHECK(verdict("version", "\"1.4.0\"") == UM_NOT_NEWER, "the running version");
    CHECK(verdict("version", "\"1.3.9\"") == UM_NOT_NEWER, "an older version: a downgrade");
    CHECK(verdict("min_version", "\"1.6.0\"") == UM_BELOW_MINIMUM, "a version below what the policy permits");
    CHECK(verdict("journal_schema", "1") == UM_JOURNAL, "an image that writes an older journal than the board holds");
    CHECK(verdict("image_size", "1572865") == UM_TOO_LARGE, "one byte more than the update slot");
    CHECK(verdict("image_size", "1572864") == UM_OK, "exactly the slot fits");
    CHECK(!strcmp(um_reason(UM_REPLAY), "replay") && !strcmp(um_reason(UM_TOO_LARGE), "too_large"), "each reason has its word");
}

static void journal(void) {
    char json[1024];
    update_manifest_t m;
    update_board_t b = board();
    manifest(json, sizeof json, "journal_schema", "3");
    CHECK(update_manifest_parse(json, &m) && update_manifest_check(&m, &b) == UM_OK, "a newer journal that reads this one");
    CHECK(!update_manifest_journal_same(&m, &b), "is not the same: activation waits for reconciliation");
    b.journal_schema = 0;
    CHECK(update_manifest_check(&m, &b) == UM_JOURNAL, "records older than the image reads are refused");
    b.journal_schema = 4;
    CHECK(update_manifest_check(&m, &b) == UM_JOURNAL, "records newer than the image writes are refused");
}

static void protocol(void) {
    char json[1024];
    update_manifest_t m;
    update_board_t b = board();
    manifest(json, sizeof json, NULL, NULL);
    update_manifest_parse(json, &m);
    b.protocol = 2;
    CHECK(update_manifest_check(&m, &b) == UM_PROTOCOL, "an image that does not speak the board's protocol");
    m.protocol_max = 2;
    CHECK(update_manifest_check(&m, &b) == UM_OK, "one that speaks it too");
    m.protocol_min = 3;
    m.protocol_max = 3;
    CHECK(update_manifest_check(&m, &b) == UM_PROTOCOL, "one that no longer speaks it");
}

static void versions(void) {
    int v[3];
    CHECK(update_version_parse("10.0.1", v) && v[0] == 10 && v[2] == 1, "a version is read");
    CHECK(!update_version_parse("1.2.3-rc1", v) && !update_version_parse("1.2.3 ", v) && !update_version_parse("-1.2.3", v),
          "anything after it, or a negative part, is not");
    int a[3] = {1, 10, 0}, b[3] = {1, 9, 9};
    CHECK(update_version_cmp(a, b) > 0 && update_version_cmp(b, a) < 0 && update_version_cmp(a, a) == 0, "compared part by part");
}

// #4460 -- the manifest as tools/package_release.py writes it (its test checks the fixture is that spelling)
static void packaged(const char *path) {
    char json[2048];
    FILE *f = fopen(path, "r");
    size_t n = f ? fread(json, 1, sizeof json - 1, f) : 0;
    if (f) fclose(f);
    json[n] = 0;
    update_manifest_t m;
    CHECK(n > 0 && update_manifest_parse(json, &m), "the packager's manifest is read");
    update_board_t b = board();
    CHECK(update_manifest_check(&m, &b) == UM_OK && m.image_size == 1400000 && m.journal_schema == 2, "and accepted");
}

int main(int argc, char **argv) {
    accepted();
    unreadable();
    refused();
    journal();
    protocol();
    versions();
    packaged(argc > 1 ? argv[1] : "fixtures/update_manifest.json");
    printf("manifest_validation: %d passed, %d failed\n", passed, failed);
    return failed ? 1 : 0;
}
