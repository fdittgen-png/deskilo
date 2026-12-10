// SPDX-License-Identifier: AGPL-3.0-or-later
// #4519 host tests of the board's own identity (main/device.c), over a flash kept in memory (stubs/nvs_host.c):
//   made_once      -- the first start draws an id and a secret and keeps them before anything shows them
//   kept           -- a restart reads the same id, secret and fingerprint and draws nothing new
//   presented      -- the secret the board presents hashes to the hash its code is bound to, and is not that hash
//   wiped          -- a wiped flash makes a new identity
//   forgotten      -- #4466 the factory reset wipes the id and the secret, a payment kept beside them stays
// Run: ./run.sh (exit 0 = all passed).
#include <stdio.h>
#include <string.h>
#include "device.h"
#include "esp_random.h"
#include "mbedtls/sha256.h"
#include "nvs.h"

static int failed, passed;
#define CHECK(cond, what) do { if (cond) passed++; else { failed++; printf("FAIL %s:%d %s\n", __FILE__, __LINE__, what); } } while (0)

static void hex_of(const unsigned char *b, int n, char *out) { for (int i = 0; i < n; i++) snprintf(out + 2 * i, 3, "%02x", b[i]); }

static void sha_is_sha(void) {
    unsigned char h[32];
    char hex[65];
    mbedtls_sha256((const unsigned char *)"abc", 3, h, 0);
    hex_of(h, 32, hex);
    CHECK(!strcmp(hex, "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"), "the host SHA-256 is SHA-256 (FIPS 180-4 'abc')");
    const char *two = "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq";
    mbedtls_sha256((const unsigned char *)two, strlen(two), h, 0);
    hex_of(h, 32, hex);
    CHECK(!strcmp(hex, "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1"), "and over two blocks");
}

static device_t first;

static void made_once(void) {
    nvs_host_erase();
    int draws = esp_random_host_draws();
    CHECK(device_identity(&first) == ESP_OK, "the first start makes the identity");
    CHECK(esp_random_host_draws() == draws + 2, "from the random source: the id and the secret");
    CHECK(strlen(first.id) == 36 && first.id[14] == '4', "the id is a UUID v4");
    CHECK(strlen(first.secret_hash) == 64 && strlen(first.fingerprint) == 9, "the hash and the fingerprint are shown");
    CHECK(nvs_host_writes() >= 2, "both are kept in flash");
}

static void kept(void) {
    int draws = esp_random_host_draws(), writes = nvs_host_writes();
    device_t again;
    CHECK(device_identity(&again) == ESP_OK, "a restart reads the identity");
    CHECK(!strcmp(again.id, first.id), "the same id");
    CHECK(!strcmp(again.secret_hash, first.secret_hash) && !strcmp(again.fingerprint, first.fingerprint), "the same secret");
    CHECK(esp_random_host_draws() == draws, "nothing is drawn again");
    CHECK(nvs_host_writes() == writes, "and nothing is written again");
}

static void presented(void) {
    char secret[65];
    unsigned char raw[32], h[32];
    char hex[65];
    CHECK(device_secret_hex(secret) == ESP_OK && strlen(secret) == 64, "the secret is presented as 64 hex");
    for (int i = 0; i < 32; i++) sscanf(secret + 2 * i, "%2hhx", &raw[i]);
    mbedtls_sha256(raw, 32, h, 0);
    hex_of(h, 32, hex);
    CHECK(!strcmp(hex, first.secret_hash), "its SHA-256 is the hash the board's code is bound to");
    CHECK(strcmp(secret, first.secret_hash) != 0, "the secret is not the hash that is shown");
}

static void wiped(void) {
    nvs_host_erase();
    device_t fresh;
    char secret[65];
    CHECK(device_secret_hex(secret) != ESP_OK, "a wiped flash presents no secret");
    CHECK(device_identity(&fresh) == ESP_OK && strcmp(fresh.id, first.id) && strcmp(fresh.secret_hash, first.secret_hash),
          "and makes a new identity");
}

static void forgotten(void) {
    device_t before, after;
    char secret[65];
    nvs_handle_t h;
    device_identity(&before);
    nvs_open_from_partition("attempts", "pending", NVS_READWRITE, &h);
    nvs_set_blob(h, "attempt", "kept", 4);
    CHECK(device_forget() == ESP_OK, "the factory reset wipes the identity");
    CHECK(device_secret_hex(secret) != ESP_OK, "no secret is presented after it");
    CHECK(nvs_host_holds("kept"), "a payment kept beside it stays");
    CHECK(device_identity(&after) == ESP_OK && strcmp(after.id, before.id) && strcmp(after.secret_hash, before.secret_hash),
          "the next start makes a new identity: a new code");
    CHECK(device_forget() == ESP_OK && device_forget() == ESP_OK, "a reset of a board with no identity is no error");
}

int main(void) {
    sha_is_sha();
    made_once();
    kept();
    presented();
    wiped();
    forgotten();
    printf("device: %d passed, %d failed\n", passed, failed);
    return failed ? 1 : 0;
}
