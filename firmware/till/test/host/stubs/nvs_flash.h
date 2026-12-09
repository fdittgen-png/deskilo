// SPDX-License-Identifier: AGPL-3.0-or-later
// #4466 -- the flash's start for the host tests: always ready (stubs/nvs.h holds the store).
#pragma once
#include "nvs.h"
#define ESP_ERR_NVS_NO_FREE_PAGES 0x110d
#define ESP_ERR_NVS_NEW_VERSION_FOUND 0x1110
static inline esp_err_t nvs_flash_init(void) { return ESP_OK; }
static inline esp_err_t nvs_flash_erase(void) { return ESP_OK; }
