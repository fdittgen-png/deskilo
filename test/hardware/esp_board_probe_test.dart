// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- on a board plugged into this computer (DESKILO_BOARD_PORT names its port), the app's loader puts it in its
// download mode, finds its chip and reads back the MD5 of the start of its app partition: nothing is written. Skipped
// where no board is named, as in CI.
@TestOn('vm')
library;

import 'dart:io';

import 'package:deskilo/core/devices/esp_rom/esp_rom_loader.dart';
import 'package:deskilo/core/devices/esp_rom/usb_esp_serial.dart';
import 'package:deskilo/core/devices/usb_serial.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final port = Platform.environment['DESKILO_BOARD_PORT'];
  test('the plugged board answers the app\'s loader', () async {
    final serial = usbSerialPorts()!.open(port!);
    final esp = UsbEspSerial(serial);
    await esp.setBaudRate(115200);
    final loader = EspRomLoader(esp);
    await loader.connect();
    expect(loader.chip, isNot(EspChip.unknown));
    final md5 = await loader.flashMd5(0x20000, 0x1000);
    expect(md5, hasLength(32));
    // ignore: avoid_print
    print('chip ${loader.chip.name}, app partition start MD5 $md5');
    await loader.hardReset();
    await loader.close();
    await serial.close();
  }, skip: port == null ? 'no board named in DESKILO_BOARD_PORT' : false, timeout: const Timeout(Duration(seconds: 60)));
}
