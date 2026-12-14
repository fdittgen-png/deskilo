// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4906 -- a board on an Android device's USB port, through a fake of the app's USB host channel: the ports listed and
// relisted as cables are plugged; a port opens only once the person allowed it, and a refusal is a state the host keeps,
// never a crash; the board's frames arrive as bytes and the relay's frames leave through `write`, each one answered
// before the next; a cable pulled mid-stream ends the port and the board's link; the bytes held for a reader that takes
// none, and the bytes being written, are bounded.
import 'dart:convert';

import 'package:deskilo/core/devices/usb_link_frame.dart';
import 'package:deskilo/core/devices/usb_link_host.dart';
import 'package:deskilo/core/devices/usb_serial.dart';
import 'package:deskilo/core/devices/usb_serial_android.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _path = '/dev/bus/usb/001/002';

/// The Android side of the channel: what it answers, what it was asked, and its two event streams.
class _Android {
  _Android({this.answer = 'granted'}) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockMethodCallHandler(const MethodChannel(UsbSerialChannels.methods), (call) async {
      calls.add(call);
      return switch (call.method) {
        'request' => answer == 'throw' ? throw PlatformException(code: 'gone') : answer,
        'write' => (call.arguments as Map)['bytes'] is Uint8List ? null : throw PlatformException(code: 'bad'),
        _ => null,
      };
    })
      ..setMockStreamHandler(
        const EventChannel(UsbSerialChannels.devices),
        MockStreamHandler.inline(onListen: (args, sink) {
          devices = sink..success(paths);
        }),
      )
      ..setMockStreamHandler(
        const EventChannel(UsbSerialChannels.bytes),
        MockStreamHandler.inline(onListen: (args, sink) => bytes = sink),
      );
  }

  final String answer;
  final calls = <MethodCall>[];
  List<String> paths = const [_path];
  MockStreamHandlerEventSink? devices;
  MockStreamHandlerEventSink? bytes;

  List<String> asked(String method) => [
    for (final c in calls)
      if (c.method == method) (c.arguments as Map)['path'] as String,
  ];

  void plug(List<String> now) => devices!.success(paths = now);

  void fromBoard(List<int> data) => bytes!.success({'path': _path, 'bytes': Uint8List.fromList(data)});

  void pulled() => bytes!.success({'path': _path, 'end': true});

  static void reset() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      ..setMockMethodCallHandler(const MethodChannel(UsbSerialChannels.methods), null)
      ..setMockStreamHandler(const EventChannel(UsbSerialChannels.devices), null)
      ..setMockStreamHandler(const EventChannel(UsbSerialChannels.bytes), null);
  }
}

UsbLinkHost _host(AndroidUsbSerialPorts ports) => UsbLinkHost(
  ports: ports,
  connect: (host, port) async => throw StateError('no installation in this test'),
  installationHost: () => 'ref.supabase.co',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(_Android.reset);

  test('the ports are listed as Android sends them, and again on every plug', () async {
    final android = _Android();
    final ports = AndroidUsbSerialPorts();
    final changes = <void>[];
    ports.changes.listen(changes.add);
    await pumpEventQueue();
    expect(ports.list(), [_path]);
    android.plug(const []);
    await pumpEventQueue();
    expect(ports.list(), isEmpty);
    expect(changes, hasLength(2));
  });

  test('allowed, the port opens and is read; the board names itself and the relay answers through write', () async {
    final android = _Android();
    final ports = AndroidUsbSerialPorts();
    final host = _host(ports);
    expect(host.available, isTrue);
    expect(await host.connect(_path), UsbLinkStart.started);
    await pumpEventQueue();
    expect(android.asked('request'), [_path]);
    expect(android.asked('start'), [_path], reason: 'read only once the port is there to take the hello');

    android.fromBoard(
      UsbLinkFrame(stream: 0, kind: UsbLinkKind.hello, payload: utf8.encode('{"id":"a2fa6c72","fw":"1.4.0"}')).encode(),
    );
    await pumpEventQueue();
    expect(host.boards[_path]?.hello?.id, 'a2fa6c72');

    // a stream to another host is refused: the refusal leaves through the channel, as one frame
    android.fromBoard(UsbLinkFrame(stream: 1, kind: UsbLinkKind.open, payload: utf8.encode('example.com:443')).encode());
    await pumpEventQueue();
    final written = [
      for (final c in android.calls)
        if (c.method == 'write') ((c.arguments as Map)['bytes'] as Uint8List),
    ];
    final frames = [for (final w in written) ...UsbLinkReader().feed(w).map((d) => d.frame!)];
    expect(frames.single.kind, UsbLinkKind.error);
    expect(utf8.decode(frames.single.payload), 'host_refused');
    host.dispose();
  });

  test('refused, the port stays closed and the host keeps the refusal until it is asked again', () async {
    final android = _Android(answer: 'refused');
    final host = _host(AndroidUsbSerialPorts());
    expect(await host.connect(_path), UsbLinkStart.refused);
    expect(host.refused, {_path});
    expect(host.boards, isEmpty);
    expect(android.asked('start'), isEmpty);
    host.dispose();
  });

  test('a channel that fails or is missing is a failure to say, not a crash', () async {
    _Android(answer: 'throw');
    expect(await _host(AndroidUsbSerialPorts()).connect(_path), UsbLinkStart.failed);
    _Android.reset();
    expect(await AndroidUsbSerialPorts().request(_path), UsbSerialAccessResult.failed);
  });

  test('a refusal is forgotten once its port is unplugged', () async {
    final android = _Android(answer: 'refused');
    final host = _host(AndroidUsbSerialPorts());
    await pumpEventQueue();
    await host.connect(_path);
    android.plug(const []);
    await pumpEventQueue();
    expect(host.refused, isEmpty);
    host.dispose();
  });

  test('a cable pulled mid-stream ends the port, the board and the link', () async {
    final android = _Android();
    final host = _host(AndroidUsbSerialPorts());
    await host.connect(_path);
    android.fromBoard(UsbLinkFrame(stream: 0, kind: UsbLinkKind.hello, payload: utf8.encode('{"id":"b1"}')).encode());
    await pumpEventQueue();
    expect(host.boards.keys, [_path]);
    android.pulled();
    await pumpEventQueue();
    expect(host.boards, isEmpty);
    expect(android.asked('close'), [_path]);
    host.dispose();
  });

  test('bytes held for a reader that takes none end the port past their bound', () async {
    final android = _Android();
    final ports = AndroidUsbSerialPorts();
    expect(await ports.request(_path), UsbSerialAccessResult.granted);
    final port = ports.open(_path) as AndroidUsbSerialPort;
    await pumpEventQueue();
    final chunk = List<int>.filled(64 * 1024, 0x41);
    for (var i = 0; i * chunk.length <= AndroidUsbSerialPort.maxHeld; i++) {
      android.fromBoard(chunk);
    }
    await pumpEventQueue();
    expect(android.asked('close'), [_path]);
    expect(port.held, greaterThan(AndroidUsbSerialPort.maxHeld));
    await expectLater(port.write(const [1]), throwsStateError, reason: 'a closed port takes no write');
  });

  test('writes past their bound are refused, and each one is done only once Android wrote it', () async {
    _Android();
    final ports = AndroidUsbSerialPorts();
    await ports.request(_path);
    final port = ports.open(_path) as AndroidUsbSerialPort;
    final first = port.write(List<int>.filled(AndroidUsbSerialPort.maxWriting, 1));
    await expectLater(port.write(const [1]), throwsStateError);
    await first;
    await port.write(const [1]);
    await port.close();
  });

  test('a board answering with its log, not the link, is shown as one whose firmware to update', () async {
    final android = _Android();
    final host = _host(AndroidUsbSerialPorts());
    await host.connect(_path);
    android.fromBoard(utf8.encode('I (312) boot: ESP-IDF v5.1 2nd stage bootloader\r\n' * 60));
    await pumpEventQueue();
    expect(host.boards[_path]?.outdated, isTrue);
    expect(host.boards[_path]?.hello, isNull);
    host.dispose();
  });
}
