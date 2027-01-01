# Deskilo till terminal firmware

The firmware of the small till screen at the counter: products of the company, a priced draft per tap, cash on the
board with its change, the receipt roll on a second board, and the pairing code the app reads in
Settings › Devices. Native ESP-IDF C with LVGL; Flutter does not run on the microcontroller. The contract the board
and the app share is `contracts/embedded_till/v1`.

## Boards

One image per board profile, chosen at build time (`main/Kconfig.projbuild`); the profile is named in the pairing
code, so the app knows which board it reads.

| | LCDWiki E32R40T (`lcdwiki_e32r40t_v1`) | ideaspark ST7789 (`ideaspark_st7789_v1`) | LCDWiki E32R28T (`lcdwiki_e32r28t_v1`) | Elecrow CrowPanel Advance 10.1 in (`elecrow_p4_101_v1`) |
| --- | --- | --- | --- | --- |
| Chip, flash | ESP32-D0WD-V3, 4 MB, no PSRAM assumed | ESP-WROOM-32, 4 MB | ESP32-32E (ESP32-D0WD-V3), 4 MB; labelled "2.8\" LCD Display 240x320" | ESP32-P4 (below chip revision v3), 16 MB, 32 MB PSRAM; board V1.2/V1.3 |
| Display | ST7796S 480 × 320 landscape, RGB565 | ST7789 170 × 320 portrait | ILI9341 320 × 240 landscape, RGB565 | EK79007 1024 × 600 on two-lane MIPI-DSI (900 Mbps a lane, 51 MHz pixel clock), RGB565 |
| SPI | SCK 14, MOSI 13, MISO 12; display and touch share the bus | SCK 18, MOSI 23 | as the E32R40T | none: the panel is MIPI-DSI, its PHY on LDO3 (2.5 V), the panel on LDO4 (3.3 V) |
| LCD | CS 15, DC 2, backlight 27; reset is the board's EN (`-1`) | CS 15, DC 2, reset 4, backlight 32 | CS 15, DC 2, backlight 21; reset is the board's EN | backlight PWM 31 (30 kHz) |
| Touch | XPT2046, CS 33, IRQ 36; five-cross calibration | none: BOOT (IO0) is its one button | as the E32R40T | GT911 on I2C (SDA 45, SCL 46), reset 40, interrupt 42; reports pixels, no calibration needed |
| Drawer | GPIO21 held as an input with its pull-down, never driven | none | none (IO21 is its backlight) | none |
| Rendering | two partial buffers of 480 × 32 pixels (60 KiB) | the same | two of 320 × 32 pixels | two of 1024 × 32 pixels, copied into the frame in PSRAM; the basket's lines beside the keys |

`main/board.h` refuses to build a profile that puts two signals on one pin, or a flash size other than 4 MB
(the partition table is laid out for it); the CrowPanel P4 builds with 16 MB and its PSRAM (`partitions_p4.csv`).

The CrowPanel's Wi-Fi is its ESP32-C6, reached through `esp_hosted` over SDIO and `esp_wifi_remote` (the C6 runs
Elecrow's hosted firmware). The pins of that link differ by board revision: `sdkconfig.defaults.crowpanel-p4` is for
V1.2/V1.3 and names the lines to change for V1.0/V1.1. A board V2.0 (P4 chip revision v3) is not covered yet. The
readable pairing code keeps the profile in two bits: this is its fourth and last value, so a fifth board widens the
code first.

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

## Updates over the network

The images are development firmware: settings not encrypted (E09, #4460). Two OTA slots are reserved; a new image
marks itself as working once its screens are up, so an update that never gets there is rolled back. A task stuck past
the watchdog restarts the board with its backtrace on the serial line.

A board takes an update only when its `manifest.json` is signed by a key of the board's trust list
(`components/ota/update_trust.h`). No release key exists yet, so a normal build has an **empty** trust list and refuses
every update. A development build may trust a development public key:

```sh
# a development key pair; the private half stays on this machine and signs tools/package_release.py's packages
openssl ecparam -name prime256v1 -genkey -noout -out ~/.config/deskilo/till-dev-update.pem
openssl ec -in ~/.config/deskilo/till-dev-update.pem -pubout -out ~/.config/deskilo/till-dev-update.pub
# sdkconfig.defaults.dev (never committed):
#   CONFIG_DESKILO_OTA_DEV_TRUST=y
#   CONFIG_DESKILO_OTA_DEV_KEY="/Users/<you>/.config/deskilo/till-dev-update.pub"
#   CONFIG_DESKILO_OTA_DEV_KEY_ID="deskilo-dev-local"
#   CONFIG_DESKILO_OTA_MANIFEST_URL="https://<your host>/till/manifest.json"
idf.py -B build-dev -D SDKCONFIG=sdkconfig.dev -D SDKCONFIG_DEFAULTS="sdkconfig.defaults;sdkconfig.defaults.dev" build
```

Such a board looks for the manifest a minute after its network is up, then every six hours. It writes an accepted
image into the inactive slot while it works and checks its length and SHA-256. It restarts into the image only when no
payment is sent or kept, and when no basket or payment screen is open. The new image is on trial until the server
answers: six tries, 30 seconds apart. If its records, its screen or its input fail, or the server never answers, the
board goes back to the image it came from. `package_release.py --production` refuses an image built with the
development switch.

**The layout of a 4 MB board** (`partitions.csv`, #5257): two update slots of 1,664 KB, then the payment not yet
answered (`attempts`) and the journal of sales. A network update writes one slot and cannot move these lines. The app
compares a package's partition table, memory size and read mode with the board before an update or a repair: a package
of another layout only installs, and an install asks before it removes an identity and is refused while a payment or
sales are not settled. Every image must leave 64 KB of its slot free (`tools/package_release.py`).

**The way back over the cable**: before a write the app reads the whole memory into an encrypted backup. It stays until
the board has shown that it works (its first screen on a USB link, or the version written in `enrollment.status` over
Wi-Fi); until then Restore in Settings › Devices writes it back.

## Build, test and flash

ESP-IDF **v5.5.6** for every board, with the components in `dependencies.lock` (LVGL 8.3.11) for the three ESP32 boards
and in `dependencies.lock.esp32p4` for the CrowPanel P4.

```bash
. ~/esp/esp-idf/export.sh
cd firmware/till
idf.py -B build build                                   # E32R40T
idf.py -B build-ideaspark -D SDKCONFIG=sdkconfig.ideaspark \
  -D SDKCONFIG_DEFAULTS="sdkconfig.defaults;sdkconfig.defaults.ideaspark" build
idf.py -B build-e32r28t -D SDKCONFIG=sdkconfig.e32r28t \
  -D SDKCONFIG_DEFAULTS="sdkconfig.defaults;sdkconfig.defaults.e32r28t" build   # E32R28T (2.8 in)
# CrowPanel P4 (10.1 in):
idf.py -B build-crowpanel-p4 -D SDKCONFIG=sdkconfig.crowpanel-p4 \
  -D SDKCONFIG_DEFAULTS="sdkconfig.defaults;sdkconfig.defaults.crowpanel-p4" set-target esp32p4 build
bash test/host/run.sh       # payment, board, pairing code, calibration, shared SPI bus, server address and text rules on the host
bash test/host/run_ui.sh    # the screens in five languages (needs the LVGL of one build above)
python3 ../../tools/build_till_strings.py --check       # the board's texts (l10n/till_*.json) are generated
python3 ../../tools/till_flash.py --port <port> --build build   # refuses an image of another board (by MAC); then provision:
python3 ../../tools/till_provision.py --port <port> --role till --anon <the project's public key>
# then, on the board: the code from Deskilo › Devices; approve it there; a cashier chooses Sell on this board as me
```

**A price tag** (#4472, a board without touch such as the ideaspark): provision it with `--role tag`, reset it, hold
BOOT for 3 seconds to show its QR code, scan it in Deskilo › Devices and send the code it gives with
`python3 ../../tools/till_code.py --port <port>`. Approve the board, then choose **What it is for › Price tag** and
the item on its card. The board reads that item's name and price every 30 seconds (`tag.read`); when it cannot, it
keeps the last price and says for how many minutes it was not updated. It asks for no cashier and sells nothing.

**A seat display** (#4473): provision it with `--role seat` and connect it the same way, then choose **What it is for ›
Seat display** and the place on its card. Every 30 seconds it reads its place (`seat.read`): its name, **Free** or
**Taken** with the booking's time, and the next booking today; never who booked. It shows the place's space code
(`deskilo://space?ws=…&kind=…&id=…`, as the printed place labels): whoever scans it in the Deskilo app checks in or books
there as themselves. A place never read shows no state at all, never **Free**.

**A kiosk** (#4761): the wall screen of one level, best on the CrowPanel P4. Provision the board with `--role auto`
(or `--role kiosk`), connect it by scanning its QR code and pressing **Connect**, approve it, then choose **What it is for
› Kiosk** and the level on its card. Every 30 seconds it reads its level (`kiosk.read`): each place (the rooms and desks
booked as a whole, then the seats; at most 60 on the P4, 8 on the small boards), **Free** or **Taken** with the
booking's time, and the next booking today; never who booked. A tap on a place opens its card with the place's space
code, which the person scans in their own Deskilo app to check in or book; the card closes by itself after a minute.
A level never read shows no place at all, never **Free**; a read that fails keeps the last state and says since when.

**One image, its use chosen in the app** (#4734, #4761): a board provisioned with `--role auto` follows what the owner
chooses under **What it is for**. A board without touch shows the price tag, seat display or kiosk at once; a board
with touch (the CrowPanel P4) keeps the use in its settings and starts again on that screen, a till or a kiosk, so
changing it in the app needs no new flash. When the app chooses another use, the board starts again on it.

The firmware version shown in the pairing code is ESP-IDF's: `git describe` of the source, with `-dirty` when the
tree had changes. The CI workflow `.github/workflows/till-firmware.yml` runs the host tests, builds the three ESP32
images and, in a job of its own, the CrowPanel image, and keeps them as artifacts for 30 days.
It runs on a change to any repository file those checks read, and only then: the fixtures and tools outside this folder
are in its trigger paths, which `test/tool/firmware_change_classifier_test.dart` derives from the scripts and holds.
On the E32R40T and E32R28T the panel and the touch share one SPI bus through `main/shared_spi.c`: the panel holds the bus
until its pixel transfer ends, so a touch reading never runs during one, and every wait and transfer is bounded.
`tools/till_flash.py` reads the image's chip from its build and passes it to esptool.

## Licences

The firmware is AGPL-3.0-or-later. What the image links or embeds, and under which licence, is listed in
`third_party/NOTICE.json` with each notice file beside it.
