// SPDX-License-Identifier: AGPL-3.0-or-later
#include "serial_code.h"
#include <ctype.h>
#include <string.h>
#include "enroll.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "sdkconfig.h"
#include "till_types.h"
#include "trace.h"
#if CONFIG_ESP_CONSOLE_UART
#include "driver/uart.h"
#endif

static void (*s_send)(int, int, int64_t);

/// A line read from the console: "code " and the code; anything else is ignored.
static void take(const char *line) {
    if (strncmp(line, "code ", 5) != 0) return;
    char n[ENROLL_CODE_LEN + 1];
    if (!enroll_code_normal(line + 5, n)) { trace("a code over USB not taken: not a connection code"); return; }
    trace("a connection code over USB");
    s_send(CMD_CODE, 0, enroll_code_pack(n));
}

#if CONFIG_ESP_CONSOLE_UART
static void serial_task(void *arg) {
    char line[48];
    int n = 0;
    for (;;) {
        uint8_t c;
        if (uart_read_bytes(CONFIG_ESP_CONSOLE_UART_NUM, &c, 1, portMAX_DELAY) != 1) continue;
        if (c == '\r' || c == '\n') { line[n] = 0; if (n) take(line); n = 0; }
        else if (n < (int)sizeof line - 1 && isprint(c)) line[n++] = (char)c;
        else n = 0;   // a line too long is no code
    }
}
#endif

void serial_code_start(void (*send)(int kind, int index, int64_t value)) {
    s_send = send;
#if CONFIG_ESP_CONSOLE_UART
    if (uart_driver_install(CONFIG_ESP_CONSOLE_UART_NUM, 256, 0, 0, NULL, 0) != ESP_OK) { trace("the console cannot take a code"); return; }
    xTaskCreate(serial_task, "code", 3072, NULL, 2, NULL);
#else
    (void)take;
#endif
}
