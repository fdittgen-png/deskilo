// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- a fake ESP32 ROM loader that keeps a flash of its own, for the flasher's tests.
import 'dart:async';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show md5;
import 'package:deskilo/core/devices/esp_rom/esp_rom_loader.dart';
import 'package:deskilo/core/devices/esp_rom/esp_slip.dart';

/// An ESP32 whose ROM loader starts after EN low then IO0 low as EN rises, and keeps 4 MiB of flash.
class FakeEsp32 implements EspSerial {
  final StreamController<List<int>> _out = StreamController<List<int>>.broadcast();
  final SlipDecoder _in = SlipDecoder();
  final Uint8List flash = Uint8List(4 * 1024 * 1024)..fillRange(0, 4 * 1024 * 1024, 0xff);
  bool silent = false;
  bool corrupt = false;
  bool refuseData = false;
  bool _reset = false;
  bool inLoader = false;

  /// The chip-detect register's value: an ESP32's magic unless a test names another chip.
  int chipMagic = 0x00f01d83;
  int baud = 115200;
  int _begin = 0;
  final List<int> ops = [];

  @override
  Stream<List<int>> get bytes => _out.stream;

  /// How often the board was restarted into what its flash holds (EN released with IO0 high).
  int restarts = 0;
  bool _ioLow = false;

  @override
  Future<void> setSignals({required bool dtr, required bool rts}) async {
    if (rts && !dtr) {
      _reset = true;
      _ioLow = false;
    }
    if (dtr && !rts && _reset) {
      _ioLow = true;
      inLoader = !silent;
    }
    if (!dtr && !rts) {
      if (_reset && !_ioLow) {
        restarts++;
        inLoader = false;
      }
      _reset = false;
    }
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
        value = chipMagic;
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
