// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- the app writes a board's firmware itself, with no tool on the computer: it speaks the protocol of the ESP32's
// built-in bootloader (the ROM's serial loader) over whatever USB link the platform gives (a serial port of the desktop,
// the browser's Web Serial, a phone's USB-OTG). It puts the chip in its download mode with the two control lines, writes
// each image in blocks of 1 KiB, has the chip compute the MD5 of what it wrote and compares it with the image's own, and
// only then restarts the board: a write that does not read back the same is said, never taken for a flashed board.
// #5127 -- it also reads the board's flash back whole (the backup taken before a write), reads any register (the chip's
// revision and its MAC address, esp_chip_info.dart), and writes and checks one image at a time, so an install can
// resume after its last image read back.
// #5257 -- it asks the flash chip itself for its size, through the chip's own SPI registers: a package built for another
// size is refused before a byte is written.
import 'dart:async';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show md5;
import 'package:meta/meta.dart' show visibleForTesting;

import '../../failure/app_failure.dart' show TypedRefusal;
import '../../trace/trace_logger.dart';
import 'esp_slip.dart';

/// The cable as the loader needs it: the bytes both ways, the two control lines and the speed.
abstract interface class EspSerial {
  /// The bytes the board sends, as they arrive.
  Stream<List<int>> get bytes;

  Future<void> write(List<int> data);

  /// Sets the control lines. On the usual boards RTS pulls EN (the reset) low and DTR pulls IO0 (download mode) low.
  Future<void> setSignals({required bool dtr, required bool rts});

  Future<void> setBaudRate(int baud);

  /// Waits [time] (the reset sequence's steps); a test makes it nothing.
  Future<void> pause(Duration time);
}

/// The chips the loader knows.
enum EspChip { esp32, esp32p4, unknown }

/// One image of a firmware and where it goes in the board's flash.
typedef EspImage = ({int offset, Uint8List bytes});

/// The loader's commands (esptool's numbers).
@visibleForTesting
abstract final class EspOp {
  static const flashBegin = 0x02, flashData = 0x03, flashEnd = 0x04, sync = 0x08, writeReg = 0x09, readReg = 0x0a;
  static const spiSetParams = 0x0b, spiAttach = 0x0d, changeBaudRate = 0x0f, spiFlashMd5 = 0x13, securityInfo = 0x14;

  /// #5127 -- the ROM's own flash read: at most [_espReadBlock] bytes an answer.
  static const readFlashSlow = 0x0e;
}

/// #5127 -- the most the ROM's flash read answers at once.
const int _espReadBlock = 64;

/// The board did not answer: not in download mode, not plugged, or another program holds the port.
class EspNoAnswer implements TypedRefusal {
  const EspNoAnswer(this.op);

  final int op;

  @override
  String toString() => 'EspNoAnswer: no answer to command 0x${op.toRadixString(16)}';
}

/// The board answered a command with an error.
class EspRefused implements TypedRefusal {
  const EspRefused(this.op, this.error);

  final int op;
  final int error;

  @override
  String toString() => 'EspRefused: command 0x${op.toRadixString(16)} refused with 0x${error.toRadixString(16)}';
}

/// What the board holds at [offset] after the write is not the image: the board is not restarted on it.
class EspVerifyFailed implements TypedRefusal {
  const EspVerifyFailed(this.offset);

  final int offset;

  @override
  String toString() => 'EspVerifyFailed: the flash at 0x${offset.toRadixString(16)} does not read back as written';
}

/// The magic the ESP32 (the classic one) holds at its chip-detect register.
const int _esp32Magic = 0x00f01d83;
const int _chipDetectReg = 0x40001000;
const int _esp32p4ChipId = 18;

/// #5257 -- where each chip's SPI controller of the flash is, and its registers from there (esptool's numbers).
typedef _SpiRegs = ({int base, int usr, int usr2, int misoLength, int w0});

const Map<EspChip, _SpiRegs> _spi = {
  EspChip.esp32: (base: 0x3ff42000, usr: 0x1c, usr2: 0x24, misoLength: 0x2c, w0: 0x80),
  EspChip.esp32p4: (base: 0x5008d000, usr: 0x18, usr2: 0x20, misoLength: 0x28, w0: 0x58),
};

/// The flash's own command that reads its id, and the bits of it that are asked: maker, type, size.
const int _flashIdCommand = 0x9f, _flashIdBits = 24;
const int _spiCommand = 1 << 31, _spiAnswer = 1 << 28, _spiRun = 1 << 18, _spiCommandLength = 7 << 28;

/// How long a command's answer is waited for, and the steps of the reset into download mode (esptool's timings).
const _answerTime = Duration(seconds: 3);
const _syncAnswerTime = Duration(milliseconds: 200);
const _resetHold = Duration(milliseconds: 100);
const _bootSettle = Duration(milliseconds: 50);

/// The block a ROM writes at a time.
@visibleForTesting
const int espBlock = 0x400;

/// Talks to one board's ROM loader over [serial].
class EspRomLoader {
  EspRomLoader(this.serial) {
    _sub = serial.bytes.listen((chunk) {
      for (final p in _slip.add(chunk)) {
        if (p.length < 8 || p[0] != 0x01) continue;   // not an answer (an echo, the boot log)
        final waiting = _waiting;
        if (waiting != null && waiting.op == p[1] && !waiting.done.isCompleted) waiting.done.complete(p);
      }
    });
  }

  final EspSerial serial;
  final SlipDecoder _slip = SlipDecoder();
  late final StreamSubscription<List<int>> _sub;
  ({int op, Completer<Uint8List> done})? _waiting;
  EspChip _chip = EspChip.unknown;

  /// The chip found by [connect].
  EspChip get chip => _chip;

  Future<void> close() => _sub.cancel();

  /// Sends [op] with [data] and waits for its answer: the answer's data without its status bytes. Throws [EspNoAnswer] after
  /// [timeout] and [EspRefused] when the board says no.
  Future<Uint8List> command(int op, List<int> data, {int checksum = 0, Duration timeout = _answerTime}) async =>
      (await _exchange(op, data, checksum: checksum, timeout: timeout)).body;

  /// The value a command answers with (READ_REG's register).
  Future<int> _value(int op, List<int> data) async => (await _exchange(op, data)).value;

  /// #5127 -- the 32-bit register at [address].
  Future<int> readReg(int address) => _value(EspOp.readReg, _words([address]));

  Future<({int value, Uint8List body})> _exchange(int op, List<int> data,
      {int checksum = 0, Duration timeout = _answerTime}) async {
    final head = ByteData(8)
      ..setUint8(0, 0)
      ..setUint8(1, op)
      ..setUint16(2, data.length, Endian.little)
      ..setUint32(4, checksum, Endian.little);
    final done = Completer<Uint8List>();
    _waiting = (op: op, done: done);
    await serial.write(slipEncode([...head.buffer.asUint8List(), ...data]));
    final Uint8List answer;
    try {
      answer = await done.future.timeout(timeout);
    } on TimeoutException {
      throw EspNoAnswer(op);
    } finally {
      _waiting = null;
    }
    final size = answer[2] | answer[3] << 8;
    if (answer.length < 8 + size) throw EspNoAnswer(op);
    final body = answer.sublist(8, 8 + size);
    // the ROM ends its answer with 4 status bytes: the status, then the error
    if (body.length >= 4 && body[body.length - 4] != 0) throw EspRefused(op, body[body.length - 3]);
    return (
      value: ByteData.sublistView(answer).getUint32(4, Endian.little),
      body: body.length >= 4 ? body.sublist(0, body.length - 4) : body,
    );
  }

  /// Puts the board in its download mode (EN low, then IO0 low while EN rises) and syncs with its loader; [attempts] times.
  /// Then finds the chip and attaches its flash.
  Future<void> connect({int attempts = 5}) async {
    for (var i = 0; ; i++) {
      await _resetIntoLoader();
      try {
        await _sync();
        break;
      } on EspNoAnswer {
        if (i + 1 >= attempts) rethrow;
      }
    }
    _chip = await _detect();
    await command(EspOp.spiAttach, Uint8List(8));
    await command(EspOp.spiSetParams, _words([0, 16 * 1024 * 1024, 64 * 1024, 4 * 1024, 256, 0xffff]));
  }

  Future<void> _resetIntoLoader() async {
    await serial.setSignals(dtr: false, rts: true);   // EN low: the chip holds in reset
    await serial.pause(_resetHold);
    await serial.setSignals(dtr: true, rts: false);   // IO0 low while EN rises: the ROM's loader starts
    await serial.pause(_bootSettle);
    await serial.setSignals(dtr: false, rts: false);
  }

  Future<void> _sync() async {
    final data = [0x07, 0x07, 0x12, 0x20, ...List.filled(32, 0x55)];
    for (var i = 0; ; i++) {
      try {
        await command(EspOp.sync, data, timeout: _syncAnswerTime);
        // the loader answers a sync several times: the extra answers are let pass
        await serial.pause(_resetHold);
        return;
      } on EspNoAnswer {
        if (i >= 6) rethrow;
      }
    }
  }

  Future<EspChip> _detect() async {
    if (await _value(EspOp.readReg, _words([_chipDetectReg])) == _esp32Magic) return EspChip.esp32;
    // the chips after the ESP32 name themselves in their security information
    try {
      final info = await command(EspOp.securityInfo, const []);
      if (info.length >= 16 && ByteData.sublistView(info).getUint32(12, Endian.little) == _esp32p4ChipId) return EspChip.esp32p4;
    } on TypedRefusal catch (e, st) {
      // a chip that does not answer this command is one the app does not know
      TraceLogger.instance.warn('devices', 'the chip did not name itself', error: e, stackTrace: st);
      return EspChip.unknown;
    }
    return EspChip.unknown;
  }

  /// Raises the link's speed to [baud], on the board then here.
  Future<void> changeBaudRate(int baud) async {
    await command(EspOp.changeBaudRate, _words([baud, 0]));
    await serial.setBaudRate(baud);
    await serial.pause(_bootSettle);
  }

  /// Writes [images] in order, [progress] told the bytes written of all; then checks each by the MD5 the board computes.
  /// Throws [EspVerifyFailed] when one does not read back as written.
  Future<void> flash(List<EspImage> images, {void Function(int written, int total)? progress}) async {
    final total = images.fold(0, (a, i) => a + i.bytes.length);
    var written = 0;
    for (final image in images) {
      await writeImage(image, progress: (n) => progress?.call(written + n, total));
      written += image.bytes.length;
    }
    for (final image in images) {
      await verifyImage(image);
    }
  }

  /// #5127 -- writes one [image], [progress] told its bytes written.
  Future<void> writeImage(EspImage image, {void Function(int written)? progress}) async {
    final size = image.bytes.length;
    final blocks = (size + espBlock - 1) ~/ espBlock;
    // erasing takes the board time: about a second per 64 KiB, with a margin
    final erase = Duration(seconds: 5 + size ~/ (64 * 1024));
    await command(EspOp.flashBegin, _words([size, blocks, espBlock, image.offset, if (_chip == EspChip.esp32p4) 0]), timeout: erase);
    for (var seq = 0; seq < blocks; seq++) {
      final from = seq * espBlock;
      final block = Uint8List(espBlock)
        ..fillRange(0, espBlock, 0xff)
        ..setRange(0, (size - from).clamp(0, espBlock), image.bytes, from);
      await command(EspOp.flashData, [..._words([espBlock, seq, 0, 0]), ...block], checksum: espChecksum(block));
      progress?.call((from + espBlock).clamp(0, size));
    }
  }

  /// #5127 -- whether the board's flash holds [image] where it goes, by the MD5 the board computes of what it reads back.
  Future<bool> holds(EspImage image) async =>
      await flashMd5(image.offset, image.bytes.length) == md5.convert(image.bytes).toString();

  /// #5127 -- throws [EspVerifyFailed] when the board's flash does not read back as [image].
  Future<void> verifyImage(EspImage image) async {
    if (!await holds(image)) throw EspVerifyFailed(image.offset);
  }

  /// #5127 -- [size] bytes of the board's flash from [offset], read back by the ROM [_espReadBlock] bytes at a time;
  /// [progress] told the bytes read.
  Future<Uint8List> readFlash(int offset, int size, {void Function(int read)? progress}) async {
    final out = Uint8List(size);
    for (var at = 0; at < size; at += _espReadBlock) {
      final n = size - at < _espReadBlock ? size - at : _espReadBlock;
      final block = await command(EspOp.readFlashSlow, _words([offset + at, n]));
      if (block.length < n) throw const EspNoAnswer(EspOp.readFlashSlow);
      out.setRange(at, at + n, block);
      progress?.call(at + n);
    }
    return out;
  }

  /// #5257 -- writes [value] to the 32-bit register at [address].
  Future<void> writeReg(int address, int value) => command(EspOp.writeReg, _words([address, value, 0xffffffff, 0]));

  /// #5257 -- the size of the board's flash in bytes, as the flash chip says it; null when it names none this app knows
  /// (or the chip's registers are not known).
  Future<int?> flashSize() async {
    final regs = _spi[_chip];
    if (regs == null) return null;
    final usr = await readReg(regs.base + regs.usr), usr2 = await readReg(regs.base + regs.usr2);
    await writeReg(regs.base + regs.misoLength, _flashIdBits - 1);
    await writeReg(regs.base + regs.usr, _spiCommand | _spiAnswer);
    await writeReg(regs.base + regs.usr2, _spiCommandLength | _flashIdCommand);
    await writeReg(regs.base + regs.w0, 0);
    await writeReg(regs.base, _spiRun);
    for (var i = 0; await readReg(regs.base) & _spiRun != 0; i++) {
      if (i >= _spiTries) return null;
    }
    final id = await readReg(regs.base + regs.w0);
    // the controller is left as it was: the ROM writes the flash through it
    await writeReg(regs.base + regs.usr, usr);
    await writeReg(regs.base + regs.usr2, usr2);
    return espFlashBytes(id);
  }

  /// The MD5 (lower-case hex) the board computes of [size] bytes of its flash from [offset].
  Future<String> flashMd5(int offset, int size) async {
    final answer = await command(EspOp.spiFlashMd5, _words([offset, size, 0, 0]), timeout: Duration(seconds: 5 + size ~/ (256 * 1024)));
    // the ROM answers in 32 hex characters
    return String.fromCharCodes(answer.take(32)).toLowerCase();
  }

  /// Restarts the board into what it holds (EN pulsed low, IO0 left high).
  Future<void> hardReset() async {
    await serial.setSignals(dtr: false, rts: true);
    await serial.pause(_resetHold);
    await serial.setSignals(dtr: false, rts: false);
  }
}

/// How often the flash's answer is looked for.
const _spiTries = 10;

/// #5257 -- the flash size in bytes an id names in its third byte; null for one not known.
@visibleForTesting
int? espFlashBytes(int id) => switch (id >> 16 & 0xff) {
  // most makers write the size as a power of two
  final n && >= 0x14 && <= 0x1c => 1 << n,
  // the larger parts, and Adesto's
  final n && >= 0x20 && <= 0x22 => 1 << (n - 6),
  final n && >= 0x34 && <= 0x3a => 1 << (n - 0x20),
  _ => null,
};

/// The checksum the loader asks of a block: 0xEF folded with every byte by XOR.
@visibleForTesting
int espChecksum(List<int> data) => data.fold(0xef, (a, b) => a ^ b);

Uint8List _words(List<int> words) {
  final out = ByteData(words.length * 4);
  for (var i = 0; i < words.length; i++) {
    out.setUint32(i * 4, words[i], Endian.little);
  }
  return out.buffer.asUint8List();
}
