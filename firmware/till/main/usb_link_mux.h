// SPDX-License-Identifier: AGPL-3.0-or-later
// #4906 -- the board's side of its USB link: the streams it opens to its installation through the app on the computer it
// is plugged into. Pure C, fixed memory, no allocation (host-tested in test/host/usb_link_mux_test.c).
//   * Only the board opens a stream, and only to the target it was given at start (its configured host:443): the app
//     never chooses one.
//   * At most ULM_STREAMS streams. A frame for a stream the board did not open (open, data, close, error, accepted) is
//     ignored; a hello or an open from the app is ignored.
//   * The board sends on a stream only once the app answered `accepted`.
//   * The bytes the app sends are read with a fixed buffer: a run longer than a frame without a delimiter is dropped.
//     Each stream keeps what it received in a fixed ring; a ring that would overflow closes the stream (error).
//   * A challenge from the app (stream 0) is answered on stream 0 by the answer function the link was given, if any; a
//     challenge the function does not answer is left unanswered.
#pragma once
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#include "usb_link_frame.h"

#define ULM_STREAMS 2
#define ULM_RING 4096

typedef enum { ULM_FREE = 0, ULM_OPENING, ULM_OPEN, ULM_CLOSED } ulm_state_t;

typedef struct {
    ulm_state_t state;
    uint8_t id;           // the stream id on the wire (1..255; 0 is the hello)
    char why[32];         // why the stream ended, when the app or the board ended it with an error
    uint8_t ring[ULM_RING];
    size_t head, len;
} ulm_stream_t;

// How bytes go onto the cable: the whole buffer, or false (the cable is gone).
typedef bool (*ulm_write_fn)(void *ctx, const uint8_t *data, size_t n);
// The answer to the app's challenge [challenge] ([n] bytes) into [out]; its length, or 0 for no answer.
typedef size_t (*ulm_answer_fn)(void *ctx, const uint8_t *challenge, size_t n, char *out, size_t cap);

typedef struct {
    ulm_stream_t streams[ULM_STREAMS];
    char target[96];                  // host:443, the only place a stream goes
    uint8_t next_id;
    ulm_write_fn write;
    void *ctx;
    uint8_t in[ULF_MAX_WIRE];         // the bytes of the frame being read, up to its delimiter
    size_t in_len;
    bool in_dropping;                 // a run longer than any frame: dropped until its delimiter
    uint8_t out[ULF_MAX_WIRE];        // one frame being written
    ulm_answer_fn answer;             // how a challenge is answered; NULL: never
    void *answer_ctx;
} ulm_t;

// Starts the link: streams go to [target] only ("host:443", the board's own configuration), bytes are written by [write].
void ulm_init(ulm_t *m, const char *target, ulm_write_fn write, void *ctx);
// Answers the app's challenges with [answer] from now on.
void ulm_on_challenge(ulm_t *m, ulm_answer_fn answer, void *ctx);
// Says who the board is: a hello frame with [json] (shown by the app, never trusted).
bool ulm_hello(ulm_t *m, const char *json);
// Opens a stream to the target; its index (0..ULM_STREAMS-1), or -1 when all are taken or the cable is gone.
int ulm_open(ulm_t *m);
// The stream's state.
ulm_state_t ulm_state(const ulm_t *m, int s);
// Sends [n] bytes on an open (accepted) stream, in frames; false when it is not open or the cable is gone.
bool ulm_send(ulm_t *m, int s, const uint8_t *data, size_t n);
// Takes up to [cap] received bytes of the stream into [out]; how many.
size_t ulm_take(ulm_t *m, int s, uint8_t *out, size_t cap);
// Closes the stream (tells the app) and frees its slot.
void ulm_close(ulm_t *m, int s);
// Reads [n] bytes the app sent; frames are applied as they complete.
void ulm_feed(ulm_t *m, const uint8_t *data, size_t n);
