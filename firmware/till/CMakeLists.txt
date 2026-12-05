# SPDX-License-Identifier: AGPL-3.0-or-later
# #4453 (E02) -- the DesKilo till terminal firmware for the LCDWiki E32R40T (ESP32-D0WD-V3, 4 MB flash, ST7796S + XPT2046).
cmake_minimum_required(VERSION 3.16)
include($ENV{IDF_PATH}/tools/cmake/project.cmake)
# #4675 -- the ESP32-P4 board's components are solved on its own ESP-IDF and locked apart: the ESP32 boards keep
# dependencies.lock as it is
if(IDF_TARGET STREQUAL "esp32p4")
    idf_build_set_property(DEPENDENCIES_LOCK dependencies.lock.esp32p4)
endif()
project(deskilo_till)
