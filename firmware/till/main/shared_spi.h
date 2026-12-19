// SPDX-License-Identifier: AGPL-3.0-or-later
// #4453 (E02) -- the one SPI bus the panel and the touch controller share (SPI2 on the E32R40T and the E32R28T): whoever
// uses it holds it, and the panel holds it from the start of a pixel transfer until that transfer's end is signalled, so a
// touch reading never runs while pixels are on the wire and the two chips are never selected together. Every wait for the
// bus is bounded, and so is every transfer: a pixel transfer beyond the bus's largest, or more touch readings than one
// sample takes, are refused before the bus is taken. The bus calls themselves are the board's (shared_spi_ops_t), so the
// host tests run these rules against a recorded bus.
#pragma once
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

// The longest a panel call waits for the bus: well above one whole partial buffer at the panel's clock.
#define SHARED_SPI_LCD_WAIT_MS 200
// The longest a touch reading waits for the bus: above one pixel transfer, so only a stuck transfer makes it give up.
#define SHARED_SPI_TOUCH_WAIT_MS 50
// The touch readings one sample takes at most (X and Y, four times each).
#define SHARED_SPI_TOUCH_MAX_READS 8
// The bytes of one panel command's parameters at most.
#define SHARED_SPI_LCD_MAX_PARAMS 16

enum {
    SHARED_SPI_OK = 0,
    SHARED_SPI_BUSY = 1,      // the bus was not free within the wait: nothing was sent
    SHARED_SPI_TOO_LONG = 2,  // the transfer is beyond its bound: nothing was sent
    SHARED_SPI_IO = 3,        // the driver refused the transfer; the bus is free again
};

enum { SHARED_SPI_FREE = 0, SHARED_SPI_DISPLAY = 1, SHARED_SPI_TOUCH = 2 };

// The board's bus calls. take waits at most wait_ms for the bus and says whether it got it; give hands it back, and
// give_from_isr does so from the transfer's interrupt (true: a task waiting for it is to run). lcd_param sends one
// command with its parameters and returns when it is sent; lcd_color queues a pixel transfer whose end the board reports
// through shared_spi_lcd_done_isr; touch_xfer exchanges len bytes with the touch controller. Each returns 0 on success.
typedef struct {
    bool (*take)(void *ctx, uint32_t wait_ms);
    void (*give)(void *ctx);
    bool (*give_from_isr)(void *ctx);
    int (*lcd_param)(void *ctx, uint8_t cmd, const uint8_t *data, size_t len);
    int (*lcd_color)(void *ctx, uint8_t cmd, const void *pixels, size_t len);
    int (*touch_xfer)(void *ctx, const uint8_t *tx, uint8_t *rx, size_t len);
} shared_spi_ops_t;

typedef struct {
    const shared_spi_ops_t *ops;
    void *ctx;
    size_t max_color;        // the largest pixel transfer the bus was set up for, in bytes
    volatile int owner;      // SHARED_SPI_FREE, _DISPLAY or _TOUCH
} shared_spi_t;

void shared_spi_init(shared_spi_t *s, const shared_spi_ops_t *ops, void *ctx, size_t max_color);

// One panel command with its parameters (at most SHARED_SPI_LCD_MAX_PARAMS bytes), the bus held for it alone.
int shared_spi_lcd_param(shared_spi_t *s, uint8_t cmd, const uint8_t *data, size_t len);

// The window [x0,x1)x[y0,y1) and its RGB565 pixels: the bus is taken here and stays the panel's until
// shared_spi_lcd_done_isr. Refused, it is free again (nothing of this draw is in flight).
int shared_spi_lcd_draw(shared_spi_t *s, int x0, int y0, int x1, int y1, const void *pixels);

// The end of the panel's pixel transfer, from its interrupt: the bus is free again. An end no draw is waiting for
// changes nothing (it never frees a bus the touch holds). True: a task waiting for the bus is to run.
bool shared_spi_lcd_done_isr(shared_spi_t *s);

// n touch readings, one per command (XPT2046: 3 bytes each, the 12-bit value from the last two), the bus held once for
// all of them. n is 1..SHARED_SPI_TOUCH_MAX_READS.
int shared_spi_touch_read(shared_spi_t *s, const uint8_t *cmds, size_t n, uint16_t *values);
