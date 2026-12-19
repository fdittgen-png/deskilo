// SPDX-License-Identifier: AGPL-3.0-or-later
// #4453 (E02) -- the shared SPI bus's rules (shared_spi.h): one holder at a time, bounded waits, bounded transfers.
#include "shared_spi.h"

void shared_spi_init(shared_spi_t *s, const shared_spi_ops_t *ops, void *ctx, size_t max_color) {
    s->ops = ops;
    s->ctx = ctx;
    s->max_color = max_color;
    s->owner = SHARED_SPI_FREE;
}

static bool hold(shared_spi_t *s, int who, uint32_t wait_ms) {
    if (!s->ops->take(s->ctx, wait_ms)) return false;
    s->owner = who;
    return true;
}

static void release(shared_spi_t *s) {
    s->owner = SHARED_SPI_FREE;
    s->ops->give(s->ctx);
}

int shared_spi_lcd_param(shared_spi_t *s, uint8_t cmd, const uint8_t *data, size_t len) {
    if (len > SHARED_SPI_LCD_MAX_PARAMS) return SHARED_SPI_TOO_LONG;
    if (!hold(s, SHARED_SPI_DISPLAY, SHARED_SPI_LCD_WAIT_MS)) return SHARED_SPI_BUSY;
    int rc = s->ops->lcd_param(s->ctx, cmd, data, len);
    release(s);
    return rc == 0 ? SHARED_SPI_OK : SHARED_SPI_IO;
}

int shared_spi_lcd_draw(shared_spi_t *s, int x0, int y0, int x1, int y1, const void *pixels) {
    if (x0 < 0 || y0 < 0 || x1 <= x0 || y1 <= y0 || x1 > 0xFFFF || y1 > 0xFFFF) return SHARED_SPI_TOO_LONG;
    size_t len = (size_t)(x1 - x0) * (size_t)(y1 - y0) * 2;
    if (len > s->max_color) return SHARED_SPI_TOO_LONG;
    if (!hold(s, SHARED_SPI_DISPLAY, SHARED_SPI_LCD_WAIT_MS)) return SHARED_SPI_BUSY;
    const uint8_t ca[4] = {(uint8_t)(x0 >> 8), (uint8_t)x0, (uint8_t)((x1 - 1) >> 8), (uint8_t)(x1 - 1)};
    const uint8_t ra[4] = {(uint8_t)(y0 >> 8), (uint8_t)y0, (uint8_t)((y1 - 1) >> 8), (uint8_t)(y1 - 1)};
    if (s->ops->lcd_param(s->ctx, 0x2A, ca, 4) != 0 || s->ops->lcd_param(s->ctx, 0x2B, ra, 4) != 0 ||
        s->ops->lcd_color(s->ctx, 0x2C, pixels, len) != 0) {
        release(s);
        return SHARED_SPI_IO;
    }
    return SHARED_SPI_OK;   // the bus stays the panel's until the transfer's end (shared_spi_lcd_done_isr)
}

bool shared_spi_lcd_done_isr(shared_spi_t *s) {
    if (s->owner != SHARED_SPI_DISPLAY) return false;
    s->owner = SHARED_SPI_FREE;
    return s->ops->give_from_isr(s->ctx);
}

int shared_spi_touch_read(shared_spi_t *s, const uint8_t *cmds, size_t n, uint16_t *values) {
    if (n == 0 || n > SHARED_SPI_TOUCH_MAX_READS) return SHARED_SPI_TOO_LONG;
    if (!hold(s, SHARED_SPI_TOUCH, SHARED_SPI_TOUCH_WAIT_MS)) return SHARED_SPI_BUSY;
    int rc = SHARED_SPI_OK;
    for (size_t i = 0; i < n; i++) {
        uint8_t tx[3] = {cmds[i], 0, 0}, rx[3] = {0, 0, 0};
        if (s->ops->touch_xfer(s->ctx, tx, rx, sizeof tx) != 0) { rc = SHARED_SPI_IO; break; }
        values[i] = (uint16_t)((((unsigned)rx[1] << 8) | rx[2]) >> 3) & 0x0FFF;
    }
    release(s);
    return rc;
}
