// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- the app's flasher against a fake ESP32 ROM loader that keeps a flash of its own: the reset into download mode
// and the sync, the chip found, images written block by block with their checksums, each checked by the MD5 the board
// computes; a board that writes something else, one that refuses a block and one that never answers are each said.
import 'dart:typed_data';

import 'package:deskilo/core/devices/esp_rom/esp_rom_loader.dart';
import 'package:deskilo/core/devices/esp_rom/esp_slip.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_esp32.dart';

Uint8List _image(int size, int seed) => Uint8List.fromList(List.generate(size, (i) => (i * 31 + seed) & 0xff));

void main() {
  test('SLIP frames a packet with its 0xC0 and 0xDB escaped, and reads it back in any pieces', () {
    final packet = [0x01, 0xC0, 0x02, 0xDB, 0x03];
    final wire = slipEncode(packet);
    expect(wire, [0xC0, 0x01, 0xDB, 0xDC, 0x02, 0xDB, 0xDD, 0x03, 0xC0]);
    final decoder = SlipDecoder();
    final got = [for (final b in [...'noise'.codeUnits, ...wire]) ...decoder.add([b])];
    expect(got.single, packet);
  });

  test('the board is put in its download mode, synced, found to be an ESP32, and its flash attached', () async {
    final board = FakeEsp32();
    final loader = EspRomLoader(board);
    await loader.connect();
    expect(board.inLoader, isTrue);
    expect(loader.chip, EspChip.esp32);
    expect(board.ops, containsAllInOrder([EspOp.sync, EspOp.readReg, EspOp.spiAttach, EspOp.spiSetParams]));
    await loader.close();
  });

  test('the images are written where they go, checked by the board\'s own MD5, then the board restarts', () async {
    final board = FakeEsp32();
    final loader = EspRomLoader(board);
    await loader.connect();
    await loader.changeBaudRate(460800);
    expect(board.baud, 460800);
    final boot = _image(26832, 1), app = _image(70000, 2);
    final seen = <int>[];
    await loader.flash([(offset: 0x1000, bytes: boot), (offset: 0x20000, bytes: app)], progress: (n, _) => seen.add(n));
    expect(board.flash.sublist(0x1000, 0x1000 + boot.length), boot);
    expect(board.flash.sublist(0x20000, 0x20000 + app.length), app);
    expect(seen.last, boot.length + app.length);
    expect(board.ops.where((o) => o == EspOp.spiFlashMd5), hasLength(2));
    await loader.hardReset();
    await loader.close();
  });

  test('a flash that does not read back as written is said, and the board is not taken as flashed', () async {
    final board = FakeEsp32()..corrupt = true;
    final loader = EspRomLoader(board);
    await loader.connect();
    await expectLater(loader.flash([(offset: 0x20000, bytes: _image(3000, 3))]), throwsA(isA<EspVerifyFailed>()));
    await loader.close();
  });

  test('a block the board refuses stops the write with its reason', () async {
    final board = FakeEsp32()..refuseData = true;
    final loader = EspRomLoader(board);
    await loader.connect();
    await expectLater(loader.flash([(offset: 0x20000, bytes: _image(2000, 4))]), throwsA(isA<EspRefused>()));
    await loader.close();
  });

  test('a board that never answers is said after its attempts, not waited for', () async {
    final board = FakeEsp32()..silent = true;
    final loader = EspRomLoader(board);
    await expectLater(loader.connect(attempts: 2), throwsA(isA<EspNoAnswer>()));
    await loader.close();
  });

  group('#5257 the size the flash chip says', () {
    test('is asked through the chip\'s own registers, which are left as they were', () async {
      for (final (board, size, usr) in [
        (FakeEsp32(), 4 * 1024 * 1024, 0x3ff4201c),
        (FakeEsp32(p4: true), 16 * 1024 * 1024, 0x5008d018),
      ]) {
        board.regs[usr] = 0x1234;
        final loader = EspRomLoader(board);
        await loader.connect();
        expect(await loader.flashSize(), size);
        expect(board.regs[usr], 0x1234);
        await loader.close();
      }
    });

    test('by the makers\' own codes, and none for a code not known', () {
      const mb = 1024 * 1024;
      for (final (code, size) in [(0x14, mb), (0x16, 4 * mb), (0x18, 16 * mb), (0x20, 64 * mb), (0x36, 4 * mb), (0x00, null), (0xff, null)]) {
        expect(espFlashBytes(code << 16 | 0x40ef), size, reason: code.toRadixString(16));
      }
    });
  });
}
