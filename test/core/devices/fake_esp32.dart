// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- a fake ESP32 ROM loader that keeps a flash of its own, for the flasher's tests.
// #5127 -- it answers registers (its eFuses: revision and MAC address), reads its flash back, and can be cut off at a
// command, as a cable pulled out.
// #5257 -- its flash chip answers its id through the SPI controller's registers, as the chip's own.
import 'dart:async';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show md5;
import 'package:deskilo/core/devices/esp_rom/esp_rom_loader.dart';
import 'package:deskilo/core/devices/esp_rom/esp_slip.dart';
import 'package:deskilo/core/devices/usb_serial_refusal.dart';

/// An ESP32 whose ROM loader starts after EN low then IO0 low as EN rises, and keeps 4 MiB of flash.
const _mib = 1024 * 1024;

class FakeEsp32 implements EspSerial {
  final StreamController<List<int>> _out = StreamController<List<int>>.broadcast();
  final SlipDecoder _in = SlipDecoder();
  final Uint8List flash;
  /// #5127 -- an ESP32-P4: it names itself in its security information, and its eFuses are the P4's.
  FakeEsp32({bool p4 = false}) : p4 = p4, flash = Uint8List(_mib * (p4 ? 16 : 4))..fillRange(0, _mib * (p4 ? 16 : 4), 0xff) {
    if (p4) {
      chipMagic = 0;
      regs
        ..clear()
        ..addAll({0x5012d044: 0x7890abcd, 0x5012d048: 0x0000c0de, 0x5012d04c: 1 << 4 | 2});
    }
  }

  final bool p4;
  bool silent = false;
  bool corrupt = false;
  bool refuseData = false;
  bool _reset = false;
  bool inLoader = false;

  /// The chip-detect register's value: an ESP32's magic unless a test names another chip.
  int chipMagic = 0x00f01d83;

  /// #5127 -- the other registers it answers (its eFuses); any other reads 0. By default a revision 3.0 ESP32 with the
  /// MAC address 24:0a:c4:12:34:56.
  final Map<int, int> regs = {
    0x3ff5a000 + 4 * 1: 0xc4123456,
    0x3ff5a000 + 4 * 2: 0x0000240a,
    0x3ff5a000 + 4 * 3: 1 << 15,
    0x3ff5a000 + 4 * 5: 1 << 20,
    0x3ff66000 + 0x7c: 1 << 31,
  };

  /// #5257 -- what its flash chip answers when asked for its id: maker, type, size (4 MB, or the P4's 16).
  late int flashId = p4 ? 0x1840ef : 0x1640ef;

  void _writeReg(int at, int value) {
    final (base, usr2, w0) = p4 ? (0x5008d000, 0x20, 0x58) : (0x3ff42000, 0x24, 0x80);
    regs[at] = value;
    if (at == base && value == 1 << 18) {
      regs[base] = 0;
      if ((regs[base + usr2] ?? 0) & 0xff == 0x9f) regs[base + w0] = flashId;
    }
  }

  /// #5257 -- puts [bytes] in the flash at [offset], as something written before.
  void holds(int offset, Uint8List bytes) => flash.setRange(offset, offset + bytes.length, bytes);

  /// #5127 -- set by a test: the board stops answering when it is sent this command for the [cutAfter]+1th time, as a
  /// cable pulled out.
  int? cutAt;
  int cutAfter = 0;
  bool _cut = false;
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
    // a cable pulled out: the port says it is gone
    if (_cut) throw const UsbSerialRefused('/dev/fake', UsbSerialProblem.gone);
    for (final p in _in.add(data)) {
      if (inLoader) _answer(p);
    }
  }

  /// #5127 -- the cable plugged back in: the board answers again, as it was left.
  void plugBackIn() {
    _cut = false;
    cutAt = null;
  }

  /// How often [op] was sent.
  int count(int op) => ops.where((o) => o == op).length;

  void _answer(Uint8List p) {
    final r = ByteData.sublistView(p);
    final op = p[1];
    if (op == cutAt && count(op) >= cutAfter) {
      _cut = true;
      throw const UsbSerialRefused('/dev/fake', UsbSerialProblem.gone);
    }
    ops.add(op);
    final data = p.sublist(8);
    final d = ByteData.sublistView(data);
    var value = 0;
    var body = <int>[];
    var status = 0;
    switch (op) {
      case EspOp.readReg:
        final at = d.getUint32(0, Endian.little);
        value = at == 0x40001000 ? chipMagic : regs[at] ?? 0;
      case EspOp.writeReg:
        _writeReg(d.getUint32(0, Endian.little), d.getUint32(4, Endian.little));
      case EspOp.readFlashSlow:
        final at = d.getUint32(0, Endian.little);
        final size = d.getUint32(4, Endian.little);
        body = flash.sublist(at, at + size);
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
      case EspOp.securityInfo:
        final info = Uint8List(16);
        if (p4) ByteData.sublistView(info).setUint32(12, 18, Endian.little);
        body = info;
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
