// SPDX-License-Identifier: AGPL-3.0-or-later
// #4906 -- the USB link's frames against the vectors the app passes too (test/fixtures/usb_link_frames.json): each valid
// frame encodes to its wire bytes and decodes back; each invalid one is refused for its own reason; a reader that lost
// bytes finds the next frame at the next 0x00.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "cJSON.h"
#include "usb_link_frame.h"

static int failed;
#define CHECK(c, ...) do { if (!(c)) { failed++; printf("FAIL: "); printf(__VA_ARGS__); printf("\n"); } } while (0)

static size_t unhex(const char *h, uint8_t *out, size_t cap) {
    size_t n = strlen(h) / 2;
    if (n > cap) return 0;
    for (size_t i = 0; i < n; i++) { unsigned v; sscanf(h + 2 * i, "%2x", &v); out[i] = (uint8_t)v; }
    return n;
}

static ulf_result_t error_of(const char *s) {
    return !strcmp(s, "crc") ? ULF_E_CRC : !strcmp(s, "version") ? ULF_E_VERSION : !strcmp(s, "kind") ? ULF_E_KIND
         : !strcmp(s, "length") ? ULF_E_LENGTH : ULF_E_COBS;
}

static uint8_t wire[4 * ULF_MAX_WIRE], expected[4 * ULF_MAX_WIRE], payload[ULF_MAX_PAYLOAD * 2];
static ulf_frame_t frame;

int main(int argc, char **argv) {
    if (argc < 2) { printf("usage: usb_link_frame_test <usb_link_frames.json>\n"); return 2; }
    FILE *fp = fopen(argv[1], "rb");
    if (!fp) { printf("cannot read %s\n", argv[1]); return 2; }
    fseek(fp, 0, SEEK_END); long size = ftell(fp); fseek(fp, 0, SEEK_SET);
    char *text = malloc((size_t)size + 1);
    fread(text, 1, (size_t)size, fp); text[size] = 0; fclose(fp);
    cJSON *root = cJSON_Parse(text);
    CHECK(cJSON_GetObjectItem(root, "max_payload")->valueint == ULF_MAX_PAYLOAD, "the payload limit agrees");
    CHECK(cJSON_GetObjectItem(root, "version")->valueint == ULF_VERSION, "the version agrees");

    const cJSON *v;
    cJSON_ArrayForEach(v, cJSON_GetObjectItem(root, "valid")) {
        const char *name = cJSON_GetObjectItem(v, "name")->valuestring;
        size_t wn = unhex(cJSON_GetObjectItem(v, "wire_hex")->valuestring, expected, sizeof expected);
        size_t pn = unhex(cJSON_GetObjectItem(v, "payload_hex")->valuestring, payload, sizeof payload);
        memset(&frame, 0, sizeof frame);
        frame.stream = (uint8_t)cJSON_GetObjectItem(v, "stream")->valueint;
        frame.kind = (ulf_kind_t)cJSON_GetObjectItem(v, "kind")->valueint;
        frame.len = (uint16_t)pn;
        memcpy(frame.payload, payload, pn);
        size_t got = ulf_encode(&frame, wire, sizeof wire);
        CHECK(got == wn && !memcmp(wire, expected, wn), "%s: encodes to its wire bytes", name);
        ulf_frame_t back;
        ulf_result_t r = ulf_decode(expected, wn - 1, &back);
        CHECK(r == ULF_OK && back.stream == frame.stream && back.kind == frame.kind && back.len == pn
              && !memcmp(back.payload, payload, pn), "%s: decodes back", name);
    }
    cJSON_ArrayForEach(v, cJSON_GetObjectItem(root, "invalid")) {
        const char *name = cJSON_GetObjectItem(v, "name")->valuestring;
        size_t wn = unhex(cJSON_GetObjectItem(v, "wire_hex")->valuestring, expected, sizeof expected);
        ulf_result_t want = error_of(cJSON_GetObjectItem(v, "error")->valuestring);
        ulf_frame_t back;
        CHECK(ulf_decode(expected, wn, &back) == want, "%s: refused for its reason", name);
    }

    // a reader that lost the start of a frame finds the next one at the next 0x00
    memset(&frame, 0, sizeof frame);
    frame.stream = 7; frame.kind = ULF_DATA; frame.len = 3; memcpy(frame.payload, "abc", 3);
    size_t one = ulf_encode(&frame, wire, sizeof wire);
    uint8_t stream[2 * ULF_MAX_WIRE];
    memcpy(stream, wire + 2, one - 2);   // a frame cut in front of its end
    memcpy(stream + one - 2, wire, one);  // then a whole one
    size_t start = 0, found = 0;
    for (size_t i = 0; i < 2 * one - 2; i++) {
        if (stream[i] != 0) continue;
        ulf_frame_t back;
        if (ulf_decode(stream + start, i - start, &back) == ULF_OK && back.stream == 7) found++;
        start = i + 1;
    }
    CHECK(found == 1, "after lost bytes the next whole frame is read, the cut one refused");
    // a payload over the limit is not encoded
    frame.len = ULF_MAX_PAYLOAD + 1;
    CHECK(ulf_encode(&frame, wire, sizeof wire) == 0, "a payload over the limit is not encoded");

    cJSON_Delete(root);
    free(text);
    if (failed) { printf("%d failed\n", failed); return 1; }
    printf("usb_link_frame: all passed\n");
    return 0;
}
