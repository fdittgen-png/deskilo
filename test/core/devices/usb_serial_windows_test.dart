// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5125 -- the Windows serial port, proven on any computer against a fake of its Win32 seam: the ports listed and told
// apart by their USB ids, the device control block an open and a speed change set (lines kept, flow control off), the
// control lines through EscapeCommFunction, writes counted to their last byte, reads that never wait, two ports at once,
// a port that disappears, and each system error as its own refusal. Every wait is bounded; every port is closed.
import 'dart:typed_data';

import 'package:deskilo/core/devices/board_usb_ids.dart';
import 'package:deskilo/core/devices/device_code.dart' show BoardProfile;
import 'package:deskilo/core/devices/usb_serial.dart';
import 'package:deskilo/core/devices/usb_serial_refusal.dart';
import 'package:deskilo/core/devices/usb_serial_windows.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/real_async.dart';

const _limit = Duration(seconds: 5);

/// Windows as the port sees it: ports, devices, handles and what crosses each.
class _FakeWin32 implements Win32SerialApi {
  List<String> ports = ['COM3', 'COM4'];
  List<Win32UsbDevice> devices = [];
  final openErrors = <String, int>{};
  int setStateError = 0, escapeError = 0, writeError = 0;
  bool ignoreBaud = false;

  /// How many bytes one WriteFile takes of what it is given.
  int Function(int asked) takes = (asked) => asked;

  var _next = 100;
  final handles = <int, String>{};
  final closed = <int>[];
  final dcb = <int, Uint8List>{};
  final timeouts = <int, List<int>>{};
  final escapes = <int, List<int>>{};
  final written = <int, List<int>>{};
  final incoming = <int, List<Uint8List>>{};
  final readError = <int, int>{};
  int opens = 0, reads = 0;

  int handleOf(String port) => handles.entries.lastWhere((e) => e.value == port).key;

  @override
  List<String> comPorts() => ports;

  @override
  List<Win32UsbDevice> usbDevices() => devices;

  @override
  ({int handle, int error}) open(String port) {
    opens++;
    final error = openErrors[port] ?? 0;
    if (error != 0) return (handle: -1, error: error);
    final h = _next++;
    handles[h] = port;
    // as a driver hands it: 9600 baud, DTR on, CTS flow control on, 7E2
    final block = Uint8List(28);
    ByteData.sublistView(block)
      ..setUint32(0, 28, Endian.little)
      ..setUint32(4, 9600, Endian.little)
      ..setUint32(8, 1 | 1 << 2 | 1 << 4, Endian.little)
      ..setUint8(18, 7)
      ..setUint8(19, 2)
      ..setUint8(20, 2);
    dcb[h] = block;
    return (handle: h, error: 0);
  }

  @override
  ({Uint8List dcb, int error}) getCommState(int handle) => (dcb: Uint8List.fromList(dcb[handle]!), error: 0);

  @override
  int setCommState(int handle, Uint8List block) {
    if (setStateError != 0) return setStateError;
    final kept = Uint8List.fromList(block);
    if (ignoreBaud) ByteData.sublistView(kept).setUint32(4, 9600, Endian.little);
    dcb[handle] = kept;
    return 0;
  }

  @override
  int setCommTimeouts(int handle, List<int> values) {
    timeouts[handle] = values;
    return 0;
  }

  @override
  int escape(int handle, int function) {
    if (escapeError != 0) return escapeError;
    (escapes[handle] ??= []).add(function);
    return 0;
  }

  @override
  ({Uint8List bytes, int error}) read(int handle, int max) {
    reads++;
    final error = readError[handle];
    if (error != null) return (bytes: Uint8List(0), error: error);
    final queue = incoming[handle] ?? [];
    return (bytes: queue.isEmpty ? Uint8List(0) : queue.removeAt(0), error: 0);
  }

  @override
  ({int written, int error}) write(int handle, Uint8List data) {
    if (writeError != 0) return (written: 0, error: writeError);
    final n = takes(data.length);
    (written[handle] ??= []).addAll(data.take(n));
    return (written: n, error: 0);
  }

  @override
  void close(int handle) {
    closed.add(handle);
    handles.remove(handle);
  }
}

int _baud(Uint8List dcb) => ByteData.sublistView(dcb).getUint32(4, Endian.little);
int _flags(Uint8List dcb) => ByteData.sublistView(dcb).getUint32(8, Endian.little);

void main() {
  late _FakeWin32 win;
  late WindowsSerialPorts ports;
  final opened = <UsbSerialPort>[];

  UsbSerialPort open(String path) {
    final port = ports.open(path);
    opened.add(port);
    return port;
  }

  Matcher refused(UsbSerialProblem problem, {int? code}) => isA<UsbSerialRefused>()
      .having((e) => e.problem, 'problem', problem)
      .having((e) => e.code, 'code', code ?? anything);

  setUp(() {
    win = _FakeWin32();
    ports = WindowsSerialPorts(win);
  });

  tearDown(() async {
    for (final p in opened) {
      await p.close();
    }
    opened.clear();
  });

  group('listing', () {
    test('the ports present, once each, in their number order', () {
      win.ports = ['COM10', 'COM3', 'com4', r'\\.\COM3'];
      expect(ports.list(), ['COM3', 'COM4', 'COM10']);
    });

    test('a registry that cannot be read lists no port rather than failing', () {
      final broken = WindowsSerialPorts(_Throwing());
      expect(broken.list(), isEmpty);
      expect(broken.describe(), isEmpty);
    });

    test('each port is told by its USB ids: a board\'s flash UART apart from its own USB', () {
      win
        ..ports = ['COM1', 'COM3', 'COM5', 'COM6']
        ..devices = const [
          Win32UsbDevice(r'USB\VID_1A86&PID_7523\5&2A3B&0&1', portName: 'COM3'),
          Win32UsbDevice(r'USB\VID_303A&PID_1001&MI_00\6&1F&0&0000', portName: 'com5'),
          Win32UsbDevice(r'FTDIBUS\VID_0403+PID_6001+A10KX\0000', portName: 'COM6'),
        ];
      final info = {for (final i in ports.describe()) i.path: i};
      expect(info.keys, ['COM1', 'COM3', 'COM5', 'COM6']);
      expect(info['COM1']!.vendorId, isNull);
      expect(info['COM1']!.boards, isEmpty);
      expect((info['COM3']!.vendorId, info['COM3']!.productId), (0x1a86, 0x7523));
      expect(info['COM3']!.boards, contains((profile: BoardProfile.crowpanelP4, role: BoardUsbRole.flashUart)));
      expect(info['COM3']!.boards.every((b) => b.role == BoardUsbRole.flashUart), isTrue);
      expect(info['COM5']!.boards, [(profile: BoardProfile.crowpanelP4, role: BoardUsbRole.nativeUsb)]);
      expect((info['COM6']!.vendorId, info['COM6']!.productId), (0x0403, 0x6001));
      expect(info['COM6']!.boards, isEmpty);
      expect(info.values.map((i) => i.problem), everyElement(isNull));
    });

    test('a known board plugged in without its driver is named without a port; an unknown gadget is not', () {
      win
        ..ports = []
        ..devices = const [
          Win32UsbDevice(r'USB\VID_10C4&PID_EA60\0001', problem: 28),
          Win32UsbDevice(r'USB\VID_1234&PID_5678\0001', problem: 28),
        ];
      final info = ports.describe();
      expect(info, hasLength(1));
      expect(info.single.path, isNull);
      expect(info.single.problem, UsbSerialProblem.driverMissing);
      expect(info.single.boards.map((b) => b.profile), [BoardProfile.ideaspark]);
    });

    test('the ids of every board profile name the board', () {
      for (final profile in BoardProfile.values) {
        expect(
          [0x7523, 0x55d4, 0xea60, 0x1001].any(
            (pid) => [0x1a86, 0x10c4, 0x303a].any((vid) => boardUsbMatches(vid, pid).any((m) => m.profile == profile)),
          ),
          isTrue,
          reason: '${profile.key} has no USB ids',
        );
      }
      expect(boardUsbMatches(0x1234, 0x5678), isEmpty);
    });
  });

  group('opening', () {
    test('raw 8N1 at the speed it has, no flow control, both lines released, reads that return at once', () {
      final port = open('com3');
      expect(port.path, 'COM3');
      final h = win.handleOf('COM3');
      expect(_baud(win.dcb[h]!), 9600);
      expect(_flags(win.dcb[h]!), 1, reason: 'binary only: DTR and RTS off, CTS flow control off');
      expect(win.dcb[h]!.sublist(18, 21), [8, 0, 0]);
      expect(win.timeouts[h], [0xffffffff, 0, 0, 0, 2000]);
    });

    for (final (error, problem) in [
      (5, UsbSerialProblem.inUse),
      (32, UsbSerialProblem.inUse),
      (170, UsbSerialProblem.inUse),
      (1260, UsbSerialProblem.accessDenied),
      (1314, UsbSerialProblem.accessDenied),
      (2, UsbSerialProblem.gone),
      (1167, UsbSerialProblem.gone),
      (87, UsbSerialProblem.failed),
    ]) {
      test('Win32 error $error on open is refused as ${problem.name}', () {
        win.openErrors['COM3'] = error;
        expect(() => ports.open('COM3'), throwsA(refused(problem, code: error)));
      });
    }

    test('a port not there while a known board waits for its driver: the driver is missing', () {
      win.openErrors['COM7'] = 2;
      win.devices = const [Win32UsbDevice(r'USB\VID_1A86&PID_7523\0001', problem: 28)];
      expect(() => ports.open('COM7'), throwsA(refused(UsbSerialProblem.driverMissing, code: 2)));
    });

    test('a port whose device is switched off is refused as denied', () {
      win.openErrors['COM3'] = 2;
      win.devices = const [Win32UsbDevice(r'USB\VID_1A86&PID_7523\0001', portName: 'COM3', problem: 22)];
      expect(() => ports.open('COM3'), throwsA(refused(UsbSerialProblem.accessDenied, code: 2)));
    });

    test('a port the app holds is refused as in use without asking Windows; closed, it opens again', () async {
      final first = open('COM3');
      expect(() => ports.open(r'\\.\com3'), throwsA(refused(UsbSerialProblem.inUse)));
      expect(win.opens, 1);
      await first.close();
      expect(open('COM3').path, 'COM3');
    });

    test('a port whose settings are refused is closed again, not leaked', () {
      win.setStateError = 31;
      expect(() => ports.open('COM3'), throwsA(refused(UsbSerialProblem.gone, code: 31)));
      expect(win.closed, hasLength(1));
      expect(win.handles, isEmpty);
      win.setStateError = 0;
      expect(open('COM3').path, 'COM3');
    });
  });

  group('an open port', () {
    test('DTR and RTS through EscapeCommFunction, as the loader restarts a board into its download mode', () {
      (open('COM3') as UsbSerialLines)
        ..setSignals(dtr: false, rts: true)
        ..setSignals(dtr: true, rts: false)
        ..setSignals(dtr: false, rts: false);
      // SETDTR 5, CLRDTR 6, SETRTS 3, CLRRTS 4
      expect(win.escapes[win.handleOf('COM3')], [6, 3, 5, 4, 6, 4]);
    });

    test('a speed change sets the speed and keeps the lines as they were', () {
      final port = (open('COM3') as UsbSerialLines)
        ..setSignals(dtr: true, rts: false)
        ..setBaudRate(921600);
      final h = win.handleOf('COM3');
      expect(_baud(win.dcb[h]!), 921600);
      expect(_flags(win.dcb[h]!), 1 | 1 << 4, reason: 'DTR kept on, RTS kept off');
      port
        ..setSignals(dtr: false, rts: true)
        ..setBaudRate(115200);
      expect(_flags(win.dcb[h]!), 1 | 1 << 12);
    });

    test('a speed the driver does not take is refused, not trusted', () {
      final port = open('COM3') as UsbSerialLines;
      win.ignoreBaud = true;
      expect(() => port.setBaudRate(921600), throwsA(refused(UsbSerialProblem.failed)));
    });

    test('a write goes out to its last byte, however the driver takes it in pieces', () {
      final port = open('COM3');
      win.takes = (asked) => asked < 3 ? asked : 3;
      final data = List<int>.generate(1000, (i) => i & 0xff);
      port.write(data);
      expect(win.written[win.handleOf('COM3')], data);
    });

    test('a write the board stops taking is refused as timed out', () {
      final port = open('COM3');
      win.takes = (asked) => 0;
      expect(() => port.write([1, 2, 3]), throwsA(refused(UsbSerialProblem.timedOut)));
    });

    test('a control line not set is refused, with its error', () {
      final port = open('COM3') as UsbSerialLines;
      win.escapeError = 87;
      expect(() => port.setSignals(dtr: true, rts: true), throwsA(refused(UsbSerialProblem.failed, code: 87)));
    });

    test('bytes arrive on its stream as they come; reads with nothing keep it open', () async {
      final port = open('COM3');
      final h = win.handleOf('COM3');
      final got = <int>[];
      var done = false;
      final sub = port.bytes.listen(got.addAll, onDone: () => done = true);
      win.incoming[h] = [
        Uint8List.fromList([0, 13, 10]),
        Uint8List.fromList([3, 0xc0]),
      ];
      await _until(() => got.length == 5);
      expect(got, [0, 13, 10, 3, 0xc0]);
      final before = win.reads;
      await untilReal(() => win.reads > before + 5, what: 'more empty reads', timeout: _limit);
      expect(done, isFalse, reason: 'empty reads are not the end');
      await sub.cancel();
    });

    test('closed by its owner: the stream ends, the handle is closed, a later use is a state error', () async {
      final port = open('COM3');
      final h = win.handleOf('COM3');
      final end = port.bytes.drain<void>();
      await port.close();
      await end.timeout(_limit);
      expect(win.closed, [h]);
      expect(() => port.write([1]), throwsStateError);
      await port.close(); // twice is nothing
      expect(win.closed, [h]);
    });
  });

  group('a port that disappears', () {
    test('a read that fails ends the stream and frees the port; a later use says it is gone', () async {
      final port = open('COM3');
      final h = win.handleOf('COM3');
      final end = port.bytes.drain<void>();
      win.readError[h] = 1167;
      await end.timeout(_limit);
      expect(win.closed, [h]);
      expect(() => port.write([1]), throwsA(refused(UsbSerialProblem.gone, code: 1167)));
      expect(() => (port as UsbSerialLines).setBaudRate(115200), throwsA(refused(UsbSerialProblem.gone)));
      win.readError.clear();
      expect(open('COM3').path, 'COM3', reason: 'plugged in again, it opens');
    });

    test('a write that fails because the device went away ends it as gone', () async {
      final port = open('COM3');
      final end = port.bytes.drain<void>();
      win.writeError = 5; // what Windows answers on a handle whose device was pulled
      expect(() => port.write([1, 2]), throwsA(refused(UsbSerialProblem.gone, code: 5)));
      await end.timeout(_limit);
      expect(win.handles, isEmpty);
    });
  });

  test('two ports at once: each its own handle, its own bytes, its own end', () async {
    final a = open('COM3'), b = open('COM4');
    final ha = win.handleOf('COM3'), hb = win.handleOf('COM4');
    expect(ha, isNot(hb));
    a.write([1, 1]);
    b.write([2]);
    expect(win.written[ha], [1, 1]);
    expect(win.written[hb], [2]);
    final gotB = <int>[];
    b.bytes.listen(gotB.addAll);
    final endA = a.bytes.drain<void>();
    win.incoming[hb] = [
      Uint8List.fromList([9]),
    ];
    win.readError[ha] = 22;
    await endA.timeout(_limit);
    await _until(() => gotB.isNotEmpty);
    expect(gotB, [9]);
    b.write([3]);
    expect(win.written[hb], [2, 3], reason: 'one port lost leaves the other working');
  });
}

Future<void> _until(bool Function() condition) => untilReal(condition, what: 'the port', timeout: _limit);

class _Throwing implements Win32SerialApi {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError('the registry cannot be read');
}
