# Deskilo till terminal firmware

The firmware of the small till screen at the counter: products of the company, a priced draft per tap, cash on the
board with its change, the receipt roll on a second board, and the pairing code the app reads in
Settings › Devices. Native ESP-IDF C with LVGL; Flutter does not run on the microcontroller. The contract the board
and the app share is `contracts/embedded_till/v1`.

## Boards

One image per board profile, chosen at build time (`main/Kconfig.projbuild`); the profile is named in the pairing
code, so the app knows which board it reads.

| | LCDWiki E32R40T (`lcdwiki_e32r40t_v1`) | ideaspark ST7789 (`ideaspark_st7789_v1`) | LCDWiki E32R28T (`lcdwiki_e32r28t_v1`) |
| --- | --- | --- | --- |
| Chip, flash | ESP32-D0WD-V3, 4 MB, no PSRAM assumed | ESP-WROOM-32, 4 MB | ESP32-32E (ESP32-D0WD-V3), 4 MB; labelled "2.8\" LCD Display 240x320" |
| Display | ST7796S 480 × 320 landscape, RGB565 | ST7789 170 × 320 portrait | ILI9341 320 × 240 landscape, RGB565 |
| SPI | SCK 14, MOSI 13, MISO 12; display and touch share the bus | SCK 18, MOSI 23 | as the E32R40T |
| LCD | CS 15, DC 2, backlight 27; reset is the board's EN (`-1`) | CS 15, DC 2, reset 4, backlight 32 | CS 15, DC 2, backlight 21; reset is the board's EN |
| Touch | XPT2046, CS 33, IRQ 36; five-cross calibration | none: BOOT (IO0) is its one button | as the E32R40T |
| Drawer | GPIO21 held as an input with its pull-down, never driven | none | none (IO21 is its backlight) |
| Rendering | two partial buffers of 480 × 32 pixels (60 KiB) | the same | two of 320 × 32 pixels |

`main/board.h` refuses to build a profile that puts two signals on one pin, or a flash size other than 4 MB
(the partition table is laid out for it).

**Keep a cash drawer and its relay physically disconnected.** A pull-down on an input cannot set the state of an
unknown external circuit; the drawer's pinout, drive stage and pulse are not yet measured (E10, #4461).

## What the till screen shows

With a published layout that sells something (#4589), the board draws it:
- its pages as tabs, from the tablet grid (else the phone's, else the desk's), each cell at its place and span;
- item keys at the board's prices, category keys opening their page, the keypad, the basket, and the total with the change once paid;
- **Take cash**, **Next customer** and **Quantity ×**.

What the board cannot do is drawn greyed out with its name: card, the other function keys, the calculator, the scan field, cash notes, customer note and studio passes. The status line opens the traces.

Without a layout, or with one that sells nothing, the board shows its own screen: the first eight products, the quantity keypad, Pay cash and Next customer. At most 6 pages, 24 cells a page and 24 products are kept (`main/board_layout.h`).

## What a board keeps

- The settings (`nvs`): Wi-Fi, the Deskilo server and its public key, the role and the language. Written by
  `tools/till_provision.py`. No one's sign-in: a server address that is not a plain `https://host[:port]` (no user,
  query or fragment; `main/server_url.c`) leaves the board unset.
- Its identity (`attempts`): an id and a secret made once, at the first start. The board connects itself to a business
  with the code its owner gets in Settings › Devices, typed on its screen; once the owner approved it, it asks for a
  cashier, and sells only under the lease a cashier gives it from the app's till drawer (the embedded-till function's
  `command`). The lease token lives in memory only; when the lease ends the board keeps its basket and asks again. The
  business and the till it serves are the server's answer, never provisioned.
- A payment sent and not yet answered (`attempts`), so it is asked again under the same request after a restart.
- The touch calibration: 48 bytes with the mark `DTC1` and a CRC-32 (`main/touch_cal.c`). A kept calibration that
  fails either, or holds values no calibration gives, is not used, and the vendor's range applies until the board is
  calibrated again (Settings, or BOOT held at start).

## Firmware that is not yet signed

The images are development firmware: not signed, settings not encrypted (E09, #4460). Two OTA slots are reserved; a
new image marks itself as working once its screens are up, so an update that never gets there is rolled back. A task
stuck past the watchdog restarts the board with its backtrace on the serial line.

## Build, test and flash

ESP-IDF **v5.3.1** and the components in `dependencies.lock` (LVGL 8.3.11).

```bash
. ~/esp/esp-idf/export.sh
cd firmware/till
idf.py -B build build                                   # E32R40T
idf.py -B build-ideaspark -D SDKCONFIG=sdkconfig.ideaspark \
  -D SDKCONFIG_DEFAULTS="sdkconfig.defaults;sdkconfig.defaults.ideaspark" build
idf.py -B build-e32r28t -D SDKCONFIG=sdkconfig.e32r28t \
  -D SDKCONFIG_DEFAULTS="sdkconfig.defaults;sdkconfig.defaults.e32r28t" build   # E32R28T (2.8 in)
bash test/host/run.sh       # payment, board, pairing code, calibration, server address and text rules on the host
bash test/host/run_ui.sh    # the screens in five languages (needs the LVGL of one build above)
python3 ../../tools/build_till_strings.py --check       # the board's texts (l10n/till_*.json) are generated
python3 ../../tools/till_flash.py --port <port> --build build   # refuses an image of another board (by MAC); then provision:
python3 ../../tools/till_provision.py --port <port> --role till --anon <the project's public key>
# then, on the board: the code from Deskilo › Devices; approve it there; a cashier chooses Sell on this board as me
```

The firmware version shown in the pairing code is ESP-IDF's: `git describe` of the source, with `-dirty` when the
tree had changes. The CI workflow `.github/workflows/till-firmware.yml` runs the host tests, builds both images and
keeps them as an artifact for 30 days.

## Licences

The firmware is AGPL-3.0-or-later. What the image links or embeds, and under which licence, is listed in
`third_party/NOTICE.json` with each notice file beside it.
