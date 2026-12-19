// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5127 -- what the board's chip says of itself once its ROM loader answers: the chip, its revision (major.minor) and
// its factory MAC address, which names this board across ports and restarts (an interrupted install is resumed only on
// the same board). The registers and bits are esptool's for each chip; a chip the loader does not know has neither.
import 'dart:typed_data';

import 'esp_rom_loader.dart';

/// The chip of a board, its revision, and its MAC address (lower-case hex, colon-separated).
typedef EspChipInfo = ({EspChip chip, int major, int minor, String mac});

// ESP32: the eFuse read registers and the APB control date register
const _esp32Efuse = 0x3ff5a000;
const _esp32ApbDate = 0x3ff66000 + 0x7c;
// ESP32-P4: eFuse block 1, which holds the MAC address and (word 2) the revision
const _p4Block1 = 0x5012d000 + 0x044;

extension EspChipInfoRead on EspRomLoader {
  /// The chip found by [EspRomLoader.connect], its revision and its MAC address.
  Future<EspChipInfo> chipInfo() async {
    switch (chip) {
      case EspChip.esp32:
        Future<int> efuse(int n) => readReg(_esp32Efuse + 4 * n);
        final word3 = await efuse(3), word5 = await efuse(5), date = await readReg(_esp32ApbDate);
        final bits = ((date >> 31) & 1) << 2 | ((word5 >> 20) & 1) << 1 | ((word3 >> 15) & 1);
        final major = const {0: 0, 1: 1, 3: 2, 7: 3}[bits] ?? 0;
        return (chip: chip, major: major, minor: (word5 >> 24) & 0x3, mac: _mac(await efuse(2), await efuse(1)));
      case EspChip.esp32p4:
        final word2 = await readReg(_p4Block1 + 4 * 2);
        final mac0 = await readReg(_p4Block1), mac1 = await readReg(_p4Block1 + 4);
        return (
          chip: chip,
          major: ((word2 >> 23) & 1) << 2 | ((word2 >> 4) & 0x3),
          minor: word2 & 0xf,
          mac: _mac(mac1, mac0),
        );
      case EspChip.unknown:
        return (chip: chip, major: 0, minor: 0, mac: '');
    }
  }
}

/// The six bytes of [high] then [low] (big-endian) after their first two.
String _mac(int high, int low) {
  final bytes = ByteData(8)
    ..setUint32(0, high)
    ..setUint32(4, low);
  return [for (var i = 2; i < 8; i++) bytes.getUint8(i).toRadixString(16).padLeft(2, '0')].join(':');
}
