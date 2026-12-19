// SPDX-License-Identifier: AGPL-3.0-or-later
// #4453 (E02) -- the panel and the touch on their one SPI bus, against a recorded bus: a touch reading never runs while a
// pixel transfer is on the wire and the two chips are never selected together, whichever of them asks first; every wait
// for the bus is bounded, so is every transfer, and a refused or failed transfer leaves the bus free.
#include <stdio.h>
#include <string.h>

#include "shared_spi.h"

static int checks, failures;
static void check(int ok, const char *what) {
    checks++;
    if (!ok) { failures++; printf("FAIL: %s\n", what); }
}

// The recorded bus: the semaphore, the two chip selects as the bus drives them, and what went over the wire.
static struct {
    int held;              // the semaphore is taken
    int lcd_cs, touch_cs;  // a chip is selected: the panel's from a pixel transfer's start to its end
    int both;              // the two were ever selected together
    int touch_in_flight;   // a touch reading ran while a pixel transfer was on the wire
    int forever_wait;      // a wait for the bus asked for no bound or for more than its bound
    uint32_t longest_wait;
    int params, colors, touches;
    size_t longest_color, longest_touch;
    int fail_param, fail_color, fail_touch;
    uint16_t raw;          // the 12-bit value each touch reading returns
    shared_spi_t *bus;
    int draw_inside_touch, draw_inside_rc;   // a draw asked from inside a touch reading (a task that preempts it)
    int touch_inside_draw, touch_inside_rc;  // a touch reading asked from inside a pixel transfer's start
} B;

static void sel(int *cs) {
    *cs = 1;
    if (B.lcd_cs && B.touch_cs) B.both = 1;
}

static bool take(void *ctx, uint32_t wait_ms) {
    if (wait_ms == 0 || wait_ms > SHARED_SPI_LCD_WAIT_MS) B.forever_wait = 1;
    if (wait_ms > B.longest_wait) B.longest_wait = wait_ms;
    if (B.held) return false;   // held past the wait: a real semaphore would give up after wait_ms
    B.held = 1;
    return true;
}
static void give(void *ctx) { B.held = 0; }
static bool give_from_isr(void *ctx) {
    B.held = 0;
    return true;
}
static int lcd_param(void *ctx, uint8_t cmd, const uint8_t *data, size_t len) {
    check(B.held, "a panel command is sent only on a held bus");
    // the command's bytes are on the wire only while this call runs: nothing else may be selected then
    if (B.lcd_cs || B.touch_cs) B.both = 1;
    B.params++;
    return B.fail_param ? -1 : 0;
}
static int lcd_color(void *ctx, uint8_t cmd, const void *pixels, size_t len) {
    check(B.held, "a pixel transfer starts only on a held bus");
    check(cmd == 0x2C, "pixels go with the memory write command");
    if (B.fail_color) return -1;
    sel(&B.lcd_cs);   // selected until the transfer's end (done, below)
    B.colors++;
    if (len > B.longest_color) B.longest_color = len;
    if (B.touch_inside_draw) {
        uint8_t c = 0xD0;
        uint16_t v;
        B.touch_inside_rc = shared_spi_touch_read(B.bus, &c, 1, &v);
    }
    return 0;
}
static int touch_xfer(void *ctx, const uint8_t *tx, uint8_t *rx, size_t len) {
    check(B.held, "a touch reading runs only on a held bus");
    if (B.lcd_cs) B.touch_in_flight = 1;
    sel(&B.touch_cs);
    B.touches++;
    if (len > B.longest_touch) B.longest_touch = len;
    if (B.draw_inside_touch) {
        static uint8_t px[8];
        B.draw_inside_rc = shared_spi_lcd_draw(B.bus, 0, 0, 2, 2, px);
    }
    uint16_t shifted = (uint16_t)(B.raw << 3);
    rx[0] = 0;
    rx[1] = (uint8_t)(shifted >> 8);
    rx[2] = (uint8_t)shifted;
    B.touch_cs = 0;
    return B.fail_touch ? -1 : 0;
}
// the pixel transfer's end, as its interrupt reports it
static bool done(shared_spi_t *s) {
    bool woken = shared_spi_lcd_done_isr(s);
    B.lcd_cs = 0;
    return woken;
}

static const shared_spi_ops_t OPS = {.take = take, .give = give, .give_from_isr = give_from_isr,
                                     .lcd_param = lcd_param, .lcd_color = lcd_color, .touch_xfer = touch_xfer};
enum { W = 480, LINES = 32, MAX = W * LINES * 2 };
static uint8_t pixels[MAX];
static const uint8_t XY[SHARED_SPI_TOUCH_MAX_READS] = {0xD0, 0x90, 0xD0, 0x90, 0xD0, 0x90, 0xD0, 0x90};

static void fresh(shared_spi_t *s) {
    memset(&B, 0, sizeof B);
    B.bus = s;
    B.raw = 1234;
    shared_spi_init(s, &OPS, NULL, MAX);
}

int main(void) {
    shared_spi_t s;
    uint16_t v[SHARED_SPI_TOUCH_MAX_READS];

    // an idle bus: the touch reads and gives it back, each value the controller's 12 bits
    fresh(&s);
    check(shared_spi_touch_read(&s, XY, SHARED_SPI_TOUCH_MAX_READS, v) == SHARED_SPI_OK, "a touch reading on a free bus");
    check(v[0] == 1234 && v[SHARED_SPI_TOUCH_MAX_READS - 1] == 1234, "each reading is the controller's 12-bit value");
    check(B.touches == SHARED_SPI_TOUCH_MAX_READS && !B.held && s.owner == SHARED_SPI_FREE, "the bus is free after the readings");

    // a draw holds the bus until its transfer ends: a touch reading in between waits, gives up and sends nothing
    fresh(&s);
    check(shared_spi_lcd_draw(&s, 0, 0, W, LINES, pixels) == SHARED_SPI_OK, "a whole partial buffer is drawn");
    check(B.params == 2 && B.colors == 1, "the window, then the pixels");
    check(B.held && s.owner == SHARED_SPI_DISPLAY && B.lcd_cs, "the bus stays the panel's while its pixels are on the wire");
    check(shared_spi_touch_read(&s, XY, SHARED_SPI_TOUCH_MAX_READS, v) == SHARED_SPI_BUSY, "a touch reading during a transfer is refused");
    check(B.touches == 0, "nothing of the refused reading went over the wire");
    check(shared_spi_lcd_draw(&s, 0, 0, W, LINES, pixels) == SHARED_SPI_BUSY, "a draw never overlaps a transfer still on the wire");
    check(B.colors == 1, "the second draw sent nothing");
    check(done(&s), "the transfer's end wakes a task waiting for the bus");
    check(!B.held && s.owner == SHARED_SPI_FREE, "the transfer's end frees the bus");
    check(shared_spi_touch_read(&s, XY, 2, v) == SHARED_SPI_OK && B.touches == 2, "the touch reads once the transfer ended");

    // whichever asks first: a draw asked while the touch holds the bus (a task preempting the reading) is refused
    fresh(&s);
    B.draw_inside_touch = 1;
    check(shared_spi_touch_read(&s, XY, 1, v) == SHARED_SPI_OK, "the touch reading that holds the bus completes");
    check(B.draw_inside_rc == SHARED_SPI_BUSY && B.colors == 0 && B.params == 0, "a draw during a touch reading sends nothing");
    B.draw_inside_touch = 0;
    // and a touch reading asked as a transfer starts
    fresh(&s);
    B.touch_inside_draw = 1;
    check(shared_spi_lcd_draw(&s, 0, 0, 10, 10, pixels) == SHARED_SPI_OK, "the draw that holds the bus starts");
    check(B.touch_inside_rc == SHARED_SPI_BUSY && B.touches == 0, "a reading as the transfer starts sends nothing");
    done(&s);

    // an end no draw waits for frees nothing: not a free bus, not a bus the touch holds
    fresh(&s);
    check(!done(&s) && !B.held && s.owner == SHARED_SPI_FREE, "a stray end on a free bus changes nothing");
    s.owner = SHARED_SPI_TOUCH;
    B.held = 1;
    check(!shared_spi_lcd_done_isr(&s) && B.held && s.owner == SHARED_SPI_TOUCH, "a stray end never frees the touch's bus");

    // bounded transfers: beyond the bus's largest, or more readings than one sample, refused before the bus is taken
    fresh(&s);
    check(shared_spi_lcd_draw(&s, 0, 0, W, LINES + 1, pixels) == SHARED_SPI_TOO_LONG, "a transfer beyond the largest is refused");
    check(shared_spi_lcd_draw(&s, 5, 0, 5, 1, pixels) == SHARED_SPI_TOO_LONG, "an empty window is refused");
    check(shared_spi_lcd_draw(&s, -1, 0, 4, 1, pixels) == SHARED_SPI_TOO_LONG, "a window off the panel is refused");
    check(shared_spi_touch_read(&s, XY, SHARED_SPI_TOUCH_MAX_READS + 1, v) == SHARED_SPI_TOO_LONG, "too many readings are refused");
    check(shared_spi_touch_read(&s, XY, 0, v) == SHARED_SPI_TOO_LONG, "no reading at all is refused");
    uint8_t big[SHARED_SPI_LCD_MAX_PARAMS + 1] = {0};
    check(shared_spi_lcd_param(&s, 0xE0, big, sizeof big) == SHARED_SPI_TOO_LONG, "a command's parameters beyond 16 bytes are refused");
    check(B.params == 0 && B.colors == 0 && B.touches == 0 && !B.held, "nothing refused took the bus or went over the wire");
    check(shared_spi_lcd_param(&s, 0xE0, big, SHARED_SPI_LCD_MAX_PARAMS) == SHARED_SPI_OK && !B.held, "a command is sent and the bus given back");

    // a transfer the driver refuses leaves the bus free: the touch still reads
    fresh(&s);
    B.fail_color = 1;
    check(shared_spi_lcd_draw(&s, 0, 0, 4, 4, pixels) == SHARED_SPI_IO, "a refused pixel transfer is an error");
    check(!B.held && s.owner == SHARED_SPI_FREE, "a refused pixel transfer frees the bus");
    B.fail_color = 0;
    B.fail_param = 1;
    check(shared_spi_lcd_draw(&s, 0, 0, 4, 4, pixels) == SHARED_SPI_IO && !B.held, "a refused window frees the bus");
    check(shared_spi_lcd_param(&s, 0x29, NULL, 0) == SHARED_SPI_IO && !B.held, "a refused command frees the bus");
    B.fail_param = 0;
    B.fail_touch = 1;
    check(shared_spi_touch_read(&s, XY, 4, v) == SHARED_SPI_IO && B.touches == 1 && !B.held, "a failed reading stops and frees the bus");
    B.fail_touch = 0;
    check(shared_spi_touch_read(&s, XY, 2, v) == SHARED_SPI_OK, "the touch reads after every refusal");

    // many frames with readings between them: the two chips never together, every wait and transfer within its bound
    fresh(&s);
    for (int frame = 0; frame < 200; frame++) {
        int lines = 1 + frame % LINES;
        check(shared_spi_lcd_draw(&s, 0, 0, W, lines, pixels) == SHARED_SPI_OK, "each frame's area is drawn");
        if (frame % 3 == 0) shared_spi_touch_read(&s, XY, SHARED_SPI_TOUCH_MAX_READS, v);   // refused: on the wire
        done(&s);
        check(shared_spi_touch_read(&s, XY, SHARED_SPI_TOUCH_MAX_READS, v) == SHARED_SPI_OK, "each reading between frames");
    }
    check(!B.both, "the panel and the touch are never selected together");
    check(!B.touch_in_flight, "a touch reading never runs during a pixel transfer");
    check(!B.forever_wait && B.longest_wait <= SHARED_SPI_LCD_WAIT_MS && B.longest_wait > 0, "every wait for the bus is bounded");
    check(B.longest_color <= MAX, "every pixel transfer is within the bus's largest");
    check(B.longest_touch == 3, "every touch reading is three bytes");
    check(B.colors == 200 && B.touches == 200 * SHARED_SPI_TOUCH_MAX_READS, "every frame and every allowed reading went over the wire");

    printf("shared_spi_test: %d checks, %d failures\n", checks, failures);
    return failures ? 1 : 0;
}
