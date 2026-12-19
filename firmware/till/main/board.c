// SPDX-License-Identifier: AGPL-3.0-or-later
#include "board.h"
#include "driver/gpio.h"
#include "driver/spi_master.h"
#include "esp_lcd_panel_io.h"
#include "esp_log.h"
#include "freertos/FreeRTOS.h"
#include "freertos/semphr.h"
#include "freertos/task.h"
#include "shared_spi.h"

static const char *TAG = "board";
#define LCD_HOST SPI2_HOST
#define LCD_CLOCK_HZ (26 * 1000 * 1000)   // 40 MHz left one board's panel black; 26 MHz is inside every unit's margin
#define TOUCH_CLOCK_HZ (2 * 1000 * 1000)
// 4-line SPI: 8-bit commands, DC on IO2. Partial buffers are 480 x 32 pixels x 2 bytes = 30 KiB each, so one transfer is bounded.
#define MAX_TRANSFER (BOARD_LCD_W * 32 * 2)

static esp_lcd_panel_io_handle_t s_io;
static spi_device_handle_t s_touch;

// #4453 -- the panel and the touch share SPI2: every call on it goes through shared_spi (one holder at a time, bounded
// waits and transfers); these are its bus calls on this board
static SemaphoreHandle_t s_bus_sem;
static shared_spi_t s_bus;
static bool bus_take(void *ctx, uint32_t wait_ms) {
    TickType_t t = pdMS_TO_TICKS(wait_ms);
    return xSemaphoreTake(s_bus_sem, t ? t : 1) == pdTRUE;
}
static void bus_give(void *ctx) { xSemaphoreGive(s_bus_sem); }
static bool bus_give_from_isr(void *ctx) {
    BaseType_t woken = pdFALSE;
    xSemaphoreGiveFromISR(s_bus_sem, &woken);
    return woken == pdTRUE;
}
static int bus_lcd_param(void *ctx, uint8_t cmd, const uint8_t *data, size_t len) {
    return esp_lcd_panel_io_tx_param(s_io, cmd, data, len) == ESP_OK ? 0 : -1;
}
static int bus_lcd_color(void *ctx, uint8_t cmd, const void *pixels, size_t len) {
    return esp_lcd_panel_io_tx_color(s_io, cmd, pixels, len) == ESP_OK ? 0 : -1;
}
static int bus_touch_xfer(void *ctx, const uint8_t *tx, uint8_t *rx, size_t len) {
    spi_transaction_t tr = {.length = len * 8, .tx_buffer = tx, .rx_buffer = rx};
    return spi_device_polling_transmit(s_touch, &tr) == ESP_OK ? 0 : -1;
}
static const shared_spi_ops_t BUS_OPS = {.take = bus_take, .give = bus_give, .give_from_isr = bus_give_from_isr,
                                         .lcd_param = bus_lcd_param, .lcd_color = bus_lcd_color,
                                         .touch_xfer = bus_touch_xfer};
static esp_err_t bus_err(int rc) {
    return rc == SHARED_SPI_OK ? ESP_OK : rc == SHARED_SPI_BUSY ? ESP_ERR_TIMEOUT
         : rc == SHARED_SPI_TOO_LONG ? ESP_ERR_INVALID_SIZE : ESP_FAIL;
}

typedef struct { uint8_t cmd; uint8_t data[16]; uint8_t len; uint16_t delay_ms; } init_cmd_t;
#if CONFIG_DESKILO_BOARD_E32R28T
// ILI9341 power-on sequence (the controller's datasheet defaults the vendor demo sets); MADCTL 0x28 = landscape (MV | BGR);
// COLMOD 0x55 = RGB565.
static const init_cmd_t INIT[] = {
    {0x01, {0}, 0, 120},
    {0x11, {0}, 0, 120},
    {0xCF, {0x00, 0xC1, 0x30}, 3, 0},
    {0xED, {0x64, 0x03, 0x12, 0x81}, 4, 0},
    {0xE8, {0x85, 0x00, 0x78}, 3, 0},
    {0xCB, {0x39, 0x2C, 0x00, 0x34, 0x02}, 5, 0},
    {0xF7, {0x20}, 1, 0},
    {0xEA, {0x00, 0x00}, 2, 0},
    {0xC0, {0x23}, 1, 0}, {0xC1, {0x10}, 1, 0}, {0xC5, {0x3E, 0x28}, 2, 0}, {0xC7, {0x86}, 1, 0},
    {0x36, {0x28}, 1, 0},
    {0x3A, {0x55}, 1, 0},
    {0xB1, {0x00, 0x18}, 2, 0},
    {0xB6, {0x08, 0x82, 0x27}, 3, 0},
    {0xF2, {0x00}, 1, 0},
    {0x26, {0x01}, 1, 0},
    {0xE0, {0x0F, 0x31, 0x2B, 0x0C, 0x0E, 0x08, 0x4E, 0xF1, 0x37, 0x07, 0x10, 0x03, 0x0E, 0x09, 0x00}, 15, 0},
    {0xE1, {0x00, 0x0E, 0x14, 0x03, 0x11, 0x07, 0x31, 0xC1, 0x48, 0x08, 0x0F, 0x0C, 0x31, 0x36, 0x0F}, 15, 0},
    {0x20, {0}, 0, 0},
    {0x29, {0}, 0, 120},
};
#else
// ST7796S power-on sequence (vendor demo values); MADCTL 0x28 = landscape (MV | BGR); COLMOD 0x55 = RGB565.
static const init_cmd_t INIT[] = {
    {0x01, {0}, 0, 120},
    {0x11, {0}, 0, 120},
    {0xF0, {0xC3}, 1, 0}, {0xF0, {0x96}, 1, 0},
    {0x36, {0x28}, 1, 0},
    {0x3A, {0x55}, 1, 0},
    {0xB4, {0x01}, 1, 0},
    {0xB7, {0xC6}, 1, 0},
    {0xC0, {0x80, 0x45}, 2, 0}, {0xC1, {0x13}, 1, 0}, {0xC2, {0xA7}, 1, 0}, {0xC5, {0x0A}, 1, 0},
    {0xE8, {0x40, 0x8A, 0x00, 0x00, 0x29, 0x19, 0xA5, 0x33}, 8, 0},
    {0xE0, {0xD0, 0x08, 0x0F, 0x06, 0x06, 0x33, 0x30, 0x33, 0x47, 0x17, 0x13, 0x13, 0x2B, 0x31}, 14, 0},
    {0xE1, {0xD0, 0x0A, 0x11, 0x0B, 0x09, 0x07, 0x2F, 0x33, 0x47, 0x38, 0x15, 0x16, 0x2C, 0x32}, 14, 0},
    {0xF0, {0x3C}, 1, 0}, {0xF0, {0x69}, 1, 0},
    // #4508 -- inversion OFF (0x20): with the vendor demo's 0x21 this panel showed every colour inverted, the QR code
    // light on dark, which scanners refuse
    {0x20, {0}, 0, 0},
    {0x29, {0}, 0, 120},
};
#endif

static bool drawn_isr(esp_lcd_panel_io_handle_t io, esp_lcd_panel_io_event_data_t *e, void *ctx);

esp_err_t board_init(void) {
    gpio_config_t bl = {.pin_bit_mask = 1ULL << PIN_LCD_BL, .mode = GPIO_MODE_OUTPUT};
    ESP_ERROR_CHECK(gpio_config(&bl));
    gpio_set_level(PIN_LCD_BL, 0);
    gpio_config_t irq = {.pin_bit_mask = 1ULL << PIN_TOUCH_IRQ, .mode = GPIO_MODE_INPUT};
    ESP_ERROR_CHECK(gpio_config(&irq));
    // #4474: the drawer's pin is held low through its pull-down and never driven (board.h); a board without one has none
#if PIN_DRAWER >= 0
    gpio_config_t drawer = {.pin_bit_mask = 1ULL << PIN_DRAWER, .mode = GPIO_MODE_INPUT, .pull_down_en = GPIO_PULLDOWN_ENABLE};
    ESP_ERROR_CHECK(gpio_config(&drawer));
#endif

    spi_bus_config_t bus = {.mosi_io_num = PIN_LCD_MOSI, .miso_io_num = PIN_LCD_MISO, .sclk_io_num = PIN_LCD_SCLK,
                            .quadwp_io_num = -1, .quadhd_io_num = -1, .max_transfer_sz = MAX_TRANSFER};
    ESP_ERROR_CHECK(spi_bus_initialize(LCD_HOST, &bus, SPI_DMA_CH_AUTO));
    esp_lcd_panel_io_spi_config_t io = {.dc_gpio_num = PIN_LCD_DC, .cs_gpio_num = PIN_LCD_CS, .pclk_hz = LCD_CLOCK_HZ,
                                        .lcd_cmd_bits = 8, .lcd_param_bits = 8, .spi_mode = 0, .trans_queue_depth = 4};
    ESP_ERROR_CHECK(esp_lcd_new_panel_io_spi((esp_lcd_spi_bus_handle_t)LCD_HOST, &io, &s_io));
    s_bus_sem = xSemaphoreCreateBinary();
    if (!s_bus_sem) return ESP_ERR_NO_MEM;
    xSemaphoreGive(s_bus_sem);
    shared_spi_init(&s_bus, &BUS_OPS, NULL, MAX_TRANSFER);
    // the end of every pixel transfer frees the bus, whether or not anyone asked to be told (board_on_drawn)
    const esp_lcd_panel_io_callbacks_t cbs = {.on_color_trans_done = drawn_isr};
    ESP_ERROR_CHECK(esp_lcd_panel_io_register_event_callbacks(s_io, &cbs, NULL));
    for (size_t i = 0; i < sizeof(INIT) / sizeof(INIT[0]); i++) {
        ESP_ERROR_CHECK(bus_err(shared_spi_lcd_param(&s_bus, INIT[i].cmd, INIT[i].data, INIT[i].len)));
        if (INIT[i].delay_ms) vTaskDelay(pdMS_TO_TICKS(INIT[i].delay_ms));
    }
    spi_device_interface_config_t t = {.clock_speed_hz = TOUCH_CLOCK_HZ, .mode = 0, .spics_io_num = PIN_TOUCH_CS, .queue_size = 1};
    ESP_ERROR_CHECK(spi_bus_add_device(LCD_HOST, &t, &s_touch));
    ESP_LOGI(TAG, "display and touch ready (%s)", BOARD_PROFILE);
    return ESP_OK;
}

void board_backlight(bool on) { gpio_set_level(PIN_LCD_BL, on ? 1 : 0); }

// #4508 -- the end of a pixel transfer, told to whoever drew, once the bus is free again
static void (*s_drawn)(void *);
static void *s_drawn_ctx;
static bool drawn_isr(esp_lcd_panel_io_handle_t io, esp_lcd_panel_io_event_data_t *e, void *ctx) {
    bool woken = shared_spi_lcd_done_isr(&s_bus);
    if (s_drawn) s_drawn(s_drawn_ctx);
    return woken;
}
void board_on_drawn(void (*done)(void *ctx), void *ctx) {
    s_drawn_ctx = ctx;
    s_drawn = done;
}

esp_err_t board_draw(int x0, int y0, int x1, int y1, const void *pixels) {
    return bus_err(shared_spi_lcd_draw(&s_bus, x0, y0, x1, y1, pixels));
}

// XPT2046 raw range of the 4.0" panel as the vendor gives it; a calibration replaces it (touch_cal_t). Landscape: the panel's
// Y axis runs along the screen's X, right to left.
touch_cal_t board_touch_cal_default(void) {
    return (touch_cal_t){.swap = 1, .x0 = 0, .rx0 = 3900, .x1 = BOARD_LCD_W - 1, .rx1 = 200,
                         .y0 = 0, .ry0 = 3900, .y1 = BOARD_LCD_H - 1, .ry1 = 200};
}
static touch_cal_t s_cal;
static bool s_cal_set;
void board_touch_set_cal(const touch_cal_t *cal) { s_cal = *cal; s_cal_set = true; }

// The XPT2046 read four times on each axis, the bus held once for the eight readings. -1: the bus was not free (a pixel
// transfer did not end within its bound) or the reading failed; 0: not touched; 1: touched.
static int touch_sample(int *rx, int *ry) {
    if (gpio_get_level(PIN_TOUCH_IRQ) != 0) return 0;
    static const uint8_t cmds[SHARED_SPI_TOUCH_MAX_READS] = {0xD0, 0x90, 0xD0, 0x90, 0xD0, 0x90, 0xD0, 0x90};
    uint16_t v[SHARED_SPI_TOUCH_MAX_READS];
    if (shared_spi_touch_read(&s_bus, cmds, SHARED_SPI_TOUCH_MAX_READS, v) != SHARED_SPI_OK) return -1;
    int sx = 0, sy = 0;
    for (int i = 0; i < SHARED_SPI_TOUCH_MAX_READS; i += 2) { sx += v[i]; sy += v[i + 1]; }
    *rx = sx / (SHARED_SPI_TOUCH_MAX_READS / 2);
    *ry = sy / (SHARED_SPI_TOUCH_MAX_READS / 2);
    return 1;
}

bool board_touch_raw(int *rx, int *ry) { return touch_sample(rx, ry) == 1; }

bool board_touch(int *x, int *y) {
    // a sample the bus could not give keeps the last answer: a press is not let go by a busy bus
    static bool last;
    static int lx, ly;
    int rx, ry, got = touch_sample(&rx, &ry);
    if (got < 0) {
        if (last) { *x = lx; *y = ly; }
        return last;
    }
    last = false;
    if (!got) return false;
    if (!s_cal_set) {
        touch_cal_t d = board_touch_cal_default();
        board_touch_set_cal(&d);
    }
    touch_cal_map(&s_cal, BOARD_LCD_W, BOARD_LCD_H, rx, ry, x, y);
    lx = *x;
    ly = *y;
    last = true;
    return true;
}

bool board_boot_button(void) {
    static bool ready;
    if (!ready) {
        gpio_config_t c = {.pin_bit_mask = 1ULL << 0, .mode = GPIO_MODE_INPUT, .pull_up_en = GPIO_PULLUP_ENABLE};
        gpio_config(&c);
        ready = true;
    }
    return gpio_get_level(0) == 0;
}
