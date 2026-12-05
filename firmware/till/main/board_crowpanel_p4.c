// SPDX-License-Identifier: AGPL-3.0-or-later
// #4675 -- the Elecrow CrowPanel Advance 10.1 in (ESP32-P4, V1.2/V1.3) behind board.h: its EK79007 1024x600 panel on
// two-lane MIPI-DSI, its GT911 touch on I2C and the backlight's PWM. The values are those of Elecrow's V1.2 board support
// (Lesson07 "Turn on the screen", Lesson05 "Touchscreen"): the MIPI PHY on LDO3 at 2.5 V, the panel on LDO4 at 3.3 V,
// 900 Mbps per lane, a 51 MHz pixel clock and the panel's porches. Its Wi-Fi is the ESP32-C6 beside it, reached through
// esp_wifi_remote (sdkconfig.defaults.crowpanel-p4): net.c keeps calling the esp_wifi API.
#include "board.h"
#include "driver/gpio.h"
#include "driver/i2c_master.h"
#include "driver/ledc.h"
#include "esp_lcd_ek79007.h"
#include "esp_lcd_mipi_dsi.h"
#include "esp_lcd_panel_ops.h"
#include "esp_lcd_touch_gt911.h"
#include "esp_ldo_regulator.h"
#include "esp_log.h"

static const char *TAG = "board";

#define DSI_LANES 2
#define DSI_LANE_MBPS 900
#define DPI_CLOCK_MHZ 51
#define LDO_MIPI_PHY 3   // VDD_MIPI_DPHY
#define LDO_MIPI_PHY_MV 2500
#define LDO_PANEL 4
#define LDO_PANEL_MV 3300
#define BL_FREQ_HZ 30000
#define BL_DUTY_ON 2000   // of 2047 (11 bits): the brightness Elecrow's support gives at 100
#define TOUCH_I2C_HZ 400000

static esp_ldo_channel_handle_t s_ldo_phy, s_ldo_panel;
static esp_lcd_panel_handle_t s_panel;
static esp_lcd_touch_handle_t s_touch;

static esp_err_t backlight_init(void) {
    const ledc_timer_config_t timer = {.speed_mode = LEDC_LOW_SPEED_MODE, .duty_resolution = LEDC_TIMER_11_BIT,
                                       .timer_num = LEDC_TIMER_0, .freq_hz = BL_FREQ_HZ, .clk_cfg = LEDC_USE_PLL_DIV_CLK};
    ESP_ERROR_CHECK(ledc_timer_config(&timer));
    const ledc_channel_config_t channel = {.gpio_num = PIN_LCD_BL, .speed_mode = LEDC_LOW_SPEED_MODE,
                                           .channel = LEDC_CHANNEL_0, .timer_sel = LEDC_TIMER_0, .duty = 0};
    return ledc_channel_config(&channel);
}

static esp_err_t panel_init(void) {
    esp_lcd_dsi_bus_handle_t bus;
    const esp_lcd_dsi_bus_config_t bus_cfg = {.bus_id = 0, .num_data_lanes = DSI_LANES,
                                              .phy_clk_src = MIPI_DSI_PHY_CLK_SRC_DEFAULT,
                                              .lane_bit_rate_mbps = DSI_LANE_MBPS};
    ESP_ERROR_CHECK(esp_lcd_new_dsi_bus(&bus_cfg, &bus));
    esp_lcd_panel_io_handle_t io;
    const esp_lcd_dbi_io_config_t dbi = {.virtual_channel = 0, .lcd_cmd_bits = 8, .lcd_param_bits = 8};
    ESP_ERROR_CHECK(esp_lcd_new_panel_io_dbi(bus, &dbi, &io));
    const esp_lcd_dpi_panel_config_t dpi = {
        .dpi_clk_src = MIPI_DSI_DPI_CLK_SRC_DEFAULT,
        .dpi_clock_freq_mhz = DPI_CLOCK_MHZ,
        .virtual_channel = 0,
        .pixel_format = LCD_COLOR_PIXEL_FORMAT_RGB565,
        .num_fbs = 1,   // the frame lives in PSRAM; LVGL draws into its own partial buffers and they are copied in
        .video_timing = {.h_size = BOARD_LCD_W, .v_size = BOARD_LCD_H,
                         .hsync_back_porch = 160, .hsync_pulse_width = 70, .hsync_front_porch = 160,
                         .vsync_back_porch = 23, .vsync_pulse_width = 10, .vsync_front_porch = 12},
        .flags.use_dma2d = true,
    };
    ek79007_vendor_config_t vendor = {.mipi_config = {.dsi_bus = bus, .dpi_config = &dpi}};
    const esp_lcd_panel_dev_config_t dev = {.reset_gpio_num = -1, .rgb_ele_order = LCD_RGB_ELEMENT_ORDER_RGB,
                                            .bits_per_pixel = 16, .vendor_config = &vendor};
    ESP_ERROR_CHECK(esp_lcd_new_panel_ek79007(io, &dev, &s_panel));
    ESP_ERROR_CHECK(esp_lcd_panel_reset(s_panel));
    return esp_lcd_panel_init(s_panel);
}

static esp_err_t touch_init(void) {
    i2c_master_bus_handle_t i2c;
    const i2c_master_bus_config_t bus = {.i2c_port = I2C_NUM_0, .sda_io_num = PIN_TOUCH_SDA, .scl_io_num = PIN_TOUCH_SCL,
                                         .clk_source = I2C_CLK_SRC_DEFAULT, .glitch_ignore_cnt = 7,
                                         .flags.enable_internal_pullup = true};
    ESP_ERROR_CHECK(i2c_new_master_bus(&bus, &i2c));
    const esp_lcd_touch_config_t cfg = {.x_max = BOARD_LCD_W, .y_max = BOARD_LCD_H, .rst_gpio_num = PIN_TOUCH_RST,
                                        .int_gpio_num = PIN_TOUCH_IRQ, .levels = {.reset = 0, .interrupt = 0}};
    // the GT911 answers at 0x5D or 0x14, by the level of its interrupt line while it is reset: both are tried
    const uint32_t addrs[] = {ESP_LCD_TOUCH_IO_I2C_GT911_ADDRESS, ESP_LCD_TOUCH_IO_I2C_GT911_ADDRESS_BACKUP};
    esp_err_t err = ESP_FAIL;
    for (size_t i = 0; i < sizeof addrs / sizeof addrs[0] && err != ESP_OK; i++) {
        esp_lcd_panel_io_handle_t io;
        esp_lcd_panel_io_i2c_config_t io_cfg = ESP_LCD_TOUCH_IO_I2C_GT911_CONFIG();
        io_cfg.dev_addr = addrs[i];
        io_cfg.scl_speed_hz = TOUCH_I2C_HZ;
        if (esp_lcd_new_panel_io_i2c(i2c, &io_cfg, &io) != ESP_OK) continue;
        esp_lcd_touch_config_t c = cfg;
        err = esp_lcd_touch_new_i2c_gt911(io, &c, &s_touch);
        if (err != ESP_OK) esp_lcd_panel_io_del(io);
    }
    return err;
}

esp_err_t board_init(void) {
    const esp_ldo_channel_config_t phy = {.chan_id = LDO_MIPI_PHY, .voltage_mv = LDO_MIPI_PHY_MV};
    ESP_ERROR_CHECK(esp_ldo_acquire_channel(&phy, &s_ldo_phy));
    const esp_ldo_channel_config_t panel = {.chan_id = LDO_PANEL, .voltage_mv = LDO_PANEL_MV};
    ESP_ERROR_CHECK(esp_ldo_acquire_channel(&panel, &s_ldo_panel));
    ESP_ERROR_CHECK(backlight_init());
    ESP_ERROR_CHECK(panel_init());
    esp_err_t touch = touch_init();
    if (touch != ESP_OK) ESP_LOGE(TAG, "the touch did not answer (%s): the screen shows, it cannot be pressed", esp_err_to_name(touch));
    ESP_LOGI(TAG, "display and touch ready (%s)", BOARD_PROFILE);
    return ESP_OK;
}

void board_backlight(bool on) {
    ledc_set_duty(LEDC_LOW_SPEED_MODE, LEDC_CHANNEL_0, on ? BL_DUTY_ON : 0);
    ledc_update_duty(LEDC_LOW_SPEED_MODE, LEDC_CHANNEL_0);
}

// #4508 -- the end of a copy into the frame, told to whoever drew
static void (*s_drawn)(void *);
static void *s_drawn_ctx;
static bool drawn_isr(esp_lcd_panel_handle_t panel, esp_lcd_dpi_panel_event_data_t *e, void *ctx) {
    if (s_drawn) s_drawn(s_drawn_ctx);
    return false;
}
void board_on_drawn(void (*done)(void *ctx), void *ctx) {
    s_drawn = done;
    s_drawn_ctx = ctx;
    const esp_lcd_dpi_panel_event_callbacks_t cbs = {.on_color_trans_done = drawn_isr};
    ESP_ERROR_CHECK(esp_lcd_dpi_panel_register_event_callbacks(s_panel, &cbs, NULL));
}

esp_err_t board_draw(int x0, int y0, int x1, int y1, const void *pixels) {
    return esp_lcd_panel_draw_bitmap(s_panel, x0, y0, x1, y1, pixels);
}

// The GT911 reports screen pixels already: the raw reading is the point, and the default calibration is the identity.
bool board_touch_raw(int *rx, int *ry) {
    if (!s_touch || esp_lcd_touch_read_data(s_touch) != ESP_OK) return false;
    uint16_t x, y, strength;
    uint8_t n = 0;
    if (!esp_lcd_touch_get_coordinates(s_touch, &x, &y, &strength, &n, 1) || n == 0) return false;
    *rx = x;
    *ry = y;
    return true;
}

touch_cal_t board_touch_cal_default(void) {
    return (touch_cal_t){.swap = 0, .x0 = 0, .rx0 = 0, .x1 = BOARD_LCD_W - 1, .rx1 = BOARD_LCD_W - 1,
                         .y0 = 0, .ry0 = 0, .y1 = BOARD_LCD_H - 1, .ry1 = BOARD_LCD_H - 1};
}
static touch_cal_t s_cal;
static bool s_cal_set;
void board_touch_set_cal(const touch_cal_t *cal) { s_cal = *cal; s_cal_set = true; }

bool board_touch(int *x, int *y) {
    int rx, ry;
    if (!board_touch_raw(&rx, &ry)) return false;
    if (!s_cal_set) {
        touch_cal_t d = board_touch_cal_default();
        board_touch_set_cal(&d);
    }
    touch_cal_map(&s_cal, BOARD_LCD_W, BOARD_LCD_H, rx, ry, x, y);
    return true;
}

// The board's BOOT key is the P4's strapping pin and is not offered as a button: a capacitive touch needs no
// calibration to be reached, so nothing waits on it at start.
bool board_boot_button(void) { return false; }
