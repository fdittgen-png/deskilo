// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5125, #5127 -- boards on pseudo-terminals (openpty) for the host's tests: each board is a program on the board's end
// of a pseudo-terminal that names itself again and again, as the firmware does, and the app opens the other end by its
// path, as it opens a serial port (held for this app alone). What a board says in its hello can change as it runs.
import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:deskilo/core/devices/usb_hosted_boards.dart';
import 'package:deskilo/core/devices/usb_link_frame.dart';
import 'package:deskilo/core/devices/usb_link_relay.dart';
import 'package:deskilo/core/devices/usb_port_info.dart';
import 'package:deskilo/core/devices/usb_serial.dart';
import 'package:deskilo/core/devices/usb_serial_native.dart';
import 'package:deskilo/core/devices/usb_serial_refusal.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _OpenptyC = Int32 Function(Pointer<Int32>, Pointer<Int32>, Pointer<Uint8>, Pointer<Void>, Pointer<Void>);
typedef _OpenptyD = int Function(Pointer<Int32>, Pointer<Int32>, Pointer<Uint8>, Pointer<Void>, Pointer<Void>);

_OpenptyD _openpty() {
  for (final open in [DynamicLibrary.process, if (Platform.isLinux) () => DynamicLibrary.open('libutil.so.1')]) {
    try {
      return open().lookupFunction<_OpenptyC, _OpenptyD>('openpty');
    } on ArgumentError {
      continue;
    }
  }
  throw StateError('no openpty');
}

/// A board on the board's end of a pseudo-terminal: it names itself as [id] every [every], with [extra] in its hello
/// (where it stands, ready); [unplug] pulls its cable.
class PtyBoard {
  PtyBoard._(this.fd, this.tty, this.id, Duration every) {
    _poll = Timer.periodic(every, (_) => _tick());
  }

  /// A new pseudo-terminal, as a cable plugged in is a new device.
  factory PtyBoard.open(String id, {required Duration every}) {
    final c = PosixLibc.instance;
    final fds = c.malloc(8).cast<Int32>();
    final name = c.malloc(128);
    expect(_openpty()(fds, fds + 1, name, nullptr, nullptr), 0);
    final boardFd = fds[0], appFd = fds[1];
    final tty = String.fromCharCodes(name.asTypedList(128).takeWhile((b) => b != 0));
    c
      ..free(fds.cast())
      ..free(name);
    expect(c.makeRaw(boardFd) && c.makeNonBlocking(boardFd), isTrue);
    // the app opens the port by its path, as it opens a serial port: the opener's own end is not kept
    c.close(appFd);
    return PtyBoard._(boardFd, tty, id, every);
  }

  final int fd;

  /// The app's end, as the computer names it.
  final String tty;
  final String id;

  /// What the hello says besides the id and the firmware.
  Map<String, Object?> extra = const {};
  late final Timer _poll;
  bool unplugged = false;

  void _tick() {
    final c = PosixLibc.instance;
    final buf = c.malloc(4096);
    try {
      c.read(fd, buf, 4096); // what the app sends is not this board's test
    } finally {
      c.free(buf);
    }
    final payload = utf8.encode(jsonEncode({'id': id, 'fw': '1.4.0', ...extra}));
    final data = UsbLinkFrame(stream: 0, kind: UsbLinkKind.hello, payload: payload).encode();
    final out = c.malloc(data.length);
    out.asTypedList(data.length).setAll(0, data);
    c
      ..write(fd, out, data.length)
      ..free(out);
  }

  void unplug() {
    if (unplugged) return;
    unplugged = true;
    _poll.cancel();
    PosixLibc.instance.close(fd);
  }
}

/// This computer's ports by the name the app sees, each a pseudo-terminal opened by its path, held for this app alone;
/// [kinds] says what a port is, as the computer describes it.
class PtyPorts implements UsbSerialPorts, UsbSerialDescribe {
  final present = <String, PtyBoard>{};
  final kinds = <String, UsbPortInfo>{};
  final opened = <String>[];

  @override
  List<String> list() => [...present.keys]..sort();

  @override
  UsbSerialPort open(String path) {
    final board = present[path];
    if (board == null) throw UsbSerialRefused(path, UsbSerialProblem.gone);
    final port = PosixSerialPorts().open(board.tty);
    opened.add(path);
    return port;
  }

  @override
  List<UsbPortInfo> describe() => [for (final p in list()) kinds[p] ?? UsbPortInfo(path: p)];
}

/// The installation's end of a stream: nothing comes from it.
class NullLinkSocket implements UsbLinkSocket {
  @override
  Stream<List<int>> get bytes => const Stream.empty();

  @override
  Future<void> add(List<int> data) async {}

  @override
  Future<void> close() async {}
}

/// The hosted boards kept in memory.
class InMemoryHostedBoardsStore implements HostedBoardsStore {
  InMemoryHostedBoardsStore([Map<String, String>? boards]) : boards = {...?boards};

  final Map<String, String> boards;

  @override
  Future<Map<String, String>> read() async => {...boards};

  @override
  Future<void> write(Map<String, String> next) async => boards
    ..clear()
    ..addAll(next);
}
