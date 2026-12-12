// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- the app's flasher against a fake ESP32 ROM loader that keeps a flash of its own: the reset into download mode
// and the sync, the chip found, images written block by block with their checksums, each checked by the MD5 the board
// computes; a board that writes something else, one that refuses a block and one that never answers are each said.
import 'dart:async';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show md5;
import 'package:deskilo/core/devices/esp_rom/esp_rom_loader.dart';
import 'package:deskilo/core/devices/esp_rom/esp_slip.dart';
import 'package:flutter_test/flutter_test.dart';

/// An ESP32 whose ROM loader starts after EN low then IO0 low as EN rises, and keeps 4 MiB of flash.
class _FakeEsp32 implements EspSerial {
  final StreamController<List<int>> _out = StreamController<List<int>>.broadcast();
  final SlipDecoder _in = SlipDecoder();
  final Uint8List flash = Uint8List(4 * 1024 * 1024)..fillRange(0, 4 * 1024 * 1024, 0xff);
  bool silent = false;
  bool corrupt = false;
  bool refuseData = false;
  bool _reset = false;
  bool inLoader = false;
  int baud = 115200;
  int _begin = 0;
  final List<int> ops = [];

  @override
  Stream<List<int>> get bytes => _out.stream;

  @override
  Future<void> setSignals({required bool dtr, required bool rts}) async {
    if (rts && !dtr) _reset = true;
    if (dtr && !rts && _reset) inLoader = !silent;
    if (!dtr && !rts) _reset = false;
  }

  @override
  Future<void> setBaudRate(int baud) async => this.baud = baud;

  @override
  Future<void> pause(Duration time) async {}

  @override
  Future<void> write(List<int> data) async {
    for (final p in _in.add(data)) {
      if (inLoader) _answer(p);
    }
  }

  void _answer(Uint8List p) {
    final r = ByteData.sublistView(p);
    final op = p[1];
    ops.add(op);
    final data = p.sublist(8);
    final d = ByteData.sublistView(data);
    var value = 0;
    var body = <int>[];
    var status = 0;
    switch (op) {
      case EspOp.readReg:
        value = 0x00f01d83;
      case EspOp.flashBegin:
        final size = d.getUint32(0, Endian.little);
        _begin = d.getUint32(12, Endian.little);
        flash.fillRange(_begin, _begin + size, 0xff);
      case EspOp.flashData:
        final len = d.getUint32(0, Endian.little);
        final seq = d.getUint32(4, Endian.little);
        final block = data.sublist(16, 16 + len);
        if (refuseData || espChecksum(block) != r.getUint32(4, Endian.little)) {
          status = 1;
        } else {
          flash.setRange(_begin + seq * espBlock, _begin + seq * espBlock + len, block);
          if (corrupt && seq == 0) flash[_begin] ^= 0x01;
        }
      case EspOp.spiFlashMd5:
        final at = d.getUint32(0, Endian.little);
        final size = d.getUint32(4, Endian.little);
        body = md5.convert(flash.sublist(at, at + size)).toString().codeUnits;
      default:
        break;
    }
    final head = ByteData(8)
      ..setUint8(0, 1)
      ..setUint8(1, op)
      ..setUint16(2, body.length + 4, Endian.little)
      ..setUint32(4, value, Endian.little);
    final answer = slipEncode([...head.buffer.asUint8List(), ...body, status, if (status == 0) 0 else 0x07, 0, 0]);
    // a boot line before it, as a real board prints: the decoder drops it
    scheduleMicrotask(() => _out.add([...'ets Jun  8 2016\r\n'.codeUnits, ...answer]));
  }
}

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
    final board = _FakeEsp32();
    final loader = EspRomLoader(board);
    await loader.connect();
    expect(board.inLoader, isTrue);
    expect(loader.chip, EspChip.esp32);
    expect(board.ops, containsAllInOrder([EspOp.sync, EspOp.readReg, EspOp.spiAttach, EspOp.spiSetParams]));
    await loader.close();
  });

  test('the images are written where they go, checked by the board\'s own MD5, then the board restarts', () async {
    final board = _FakeEsp32();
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
    final board = _FakeEsp32()..corrupt = true;
    final loader = EspRomLoader(board);
    await loader.connect();
    await expectLater(loader.flash([(offset: 0x20000, bytes: _image(3000, 3))]), throwsA(isA<EspVerifyFailed>()));
    await loader.close();
  });

  test('a block the board refuses stops the write with its reason', () async {
    final board = _FakeEsp32()..refuseData = true;
    final loader = EspRomLoader(board);
    await loader.connect();
    await expectLater(loader.flash([(offset: 0x20000, bytes: _image(2000, 4))]), throwsA(isA<EspRefused>()));
    await loader.close();
  });

  test('a board that never answers is said after its attempts, not waited for', () async {
    final board = _FakeEsp32()..silent = true;
    final loader = EspRomLoader(board);
    await expectLater(loader.connect(attempts: 2), throwsA(isA<EspNoAnswer>()));
    await loader.close();
  });
}
