// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4906 -- the app's serial port on macOS and Linux, proven without a board on a pseudo-terminal pair (openpty): the
// port's side made raw passes every byte untouched both ways (0x00, CR, LF and Ctrl-C included, which a cooked terminal
// would translate or take as a signal), frames cross it whole, and a port closed ends its stream. Both ends are made
// non-blocking and checked so before any read: a read on a blocking descriptor would hold the isolate where no timeout
// can end it. Every wait is bounded; tearDown closes every descriptor: a test fails, never hangs.
@TestOn('mac-os || linux')
library;

import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/core/devices/usb_link_frame.dart';
import 'package:deskilo/core/devices/usb_serial_native.dart';
import 'package:deskilo/core/devices/usb_serial_refusal.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/real_async.dart';

typedef _OpenptyC = Int32 Function(
  Pointer<Int32>,
  Pointer<Int32>,
  Pointer<Uint8>,
  Pointer<Void>,
  Pointer<Void>,
);
typedef _OpenptyD = int Function(
  Pointer<Int32>,
  Pointer<Int32>,
  Pointer<Uint8>,
  Pointer<Void>,
  Pointer<Void>,
);

const _limit = Duration(seconds: 5);

/// openpty: in libc on macOS and recent glibc, in libutil on older glibc
_OpenptyD _openpty() {
  for (final open in [
    DynamicLibrary.process,
    if (Platform.isLinux) () => DynamicLibrary.open('libutil.so.1'),
  ]) {
    try {
      return open().lookupFunction<_OpenptyC, _OpenptyD>('openpty');
    } on ArgumentError {
      continue;
    }
  }
  throw StateError('no openpty');
}

/// A pseudo-terminal pair: [board] is the end the board would be (written and read directly), [port] the app's port.
/// Both ends raw and non-blocking, or the test fails here, before any read.
({int board, PosixSerialPort port}) _pair() {
  final c = PosixLibc.instance;
  final fds = c.malloc(8).cast<Int32>();
  expect(_openpty()(fds, fds + 1, nullptr, nullptr, nullptr), 0);
  final board = fds[0], app = fds[1];
  c.free(fds.cast());
  expect(c.makeRaw(app) && c.makeRaw(board), isTrue);
  expect(c.makeNonBlocking(board), isTrue);
  return (board: board, port: PosixSerialPort.ofDescriptor('pty', app));
}

void _boardWrite(int fd, List<int> data) {
  final c = PosixLibc.instance;
  final buf = c.malloc(data.length);
  buf.asTypedList(data.length).setAll(0, data);
  expect(c.write(fd, buf, data.length), data.length);
  c.free(buf);
}

/// What the board's end reads, polled in real time until [want] bytes came (untilReal fails the test past its limit).
Future<List<int>> _boardRead(int fd, int want) async {
  final c = PosixLibc.instance;
  final out = <int>[];
  final buf = c.malloc(4096);
  try {
    await untilReal(
      () {
        final n = c.read(fd, buf, 4096);
        if (n > 0) out.addAll(buf.asTypedList(n));
        return out.length >= want;
      },
      what: 'the board reading $want bytes',
      timeout: _limit,
    );
  } finally {
    c.free(buf);
  }
  return out;
}

void main() {
  const tricky = [0x00, 0x0d, 0x0a, 0x03, 0x04, 0x11, 0x13, 0x7f, 0xff, 0x1b];
  final opened = <({int board, PosixSerialPort port})>[];

  ({int board, PosixSerialPort port}) pair() {
    final p = _pair();
    opened.add(p);
    return p;
  }

  tearDown(() async {
    for (final p in opened) {
      await p.port.close().timeout(_limit);
      PosixLibc.instance.close(p.board);
    }
    opened.clear();
  });

  test('from the board: every byte arrives untouched', () async {
    final p = pair();
    final got = <int>[];
    final all = Completer<void>();
    p.port.bytes.listen((b) {
      got.addAll(b);
      if (got.length >= tricky.length && !all.isCompleted) all.complete();
    });
    _boardWrite(p.board, tricky);
    await all.future.timeout(_limit);
    expect(got, tricky);
  });

  test(
    'to the board: every byte leaves untouched, and a frame crosses whole',
    () async {
      final p = pair();
      p.port.write(tricky);
      expect(await _boardRead(p.board, tricky.length), tricky);
      final frame = UsbLinkFrame(
        stream: 2,
        kind: UsbLinkKind.data,
        payload: Uint8List(900)..fillRange(0, 900, 0x0a),
      );
      final wire = frame.encode();
      p.port.write(wire);
      final read = UsbLinkReader().feed(await _boardRead(p.board, wire.length));
      expect(read.single.frame!.payload, frame.payload);
    },
  );

  test('a closed port ends its stream and refuses writes', () async {
    final p = pair();
    final done = Completer<void>();
    p.port.bytes.listen(null, onDone: done.complete);
    await p.port.close();
    await done.future.timeout(_limit);
    expect(() => p.port.write([1]), throwsStateError);
  });

  test('a path that is no port is refused when opened', () {
    expect(
      () => PosixSerialPorts().open('/dev/null-no-such-port'),
      throwsA(isA<UsbSerialRefused>().having((r) => r.problem, 'problem', UsbSerialProblem.gone)),
    );
  });
}
