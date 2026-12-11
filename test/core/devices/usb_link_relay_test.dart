// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4906 -- the relay on a loopback, without a board: a fake cable carries the board's frames, a fake socket stands for the
// installation. A stream to the installation on 443 is carried both ways, its bytes untouched (the board's TLS); any other
// host or port is refused; the installation closing a stream closes it for the board; a cable that ends ends every stream.
import 'dart:async';
import 'dart:convert';

import 'package:deskilo/core/devices/usb_link_frame.dart';
import 'package:deskilo/core/devices/usb_link_relay.dart';
import 'package:flutter_test/flutter_test.dart';

const _host = 'zwzbynivewivvjmripeb.supabase.co';

class _Socket implements UsbLinkSocket {
  final fromServer = StreamController<List<int>>();
  final sent = <List<int>>[];
  bool closed = false;

  @override
  Stream<List<int>> get bytes => fromServer.stream;

  @override
  void add(List<int> data) => sent.add(data);

  @override
  Future<void> close() async => closed = true;
}

class _Rig {
  _Rig({bool reachable = true}) {
    relay = UsbLinkRelay(
      fromBoard: cable.stream,
      toBoard: (b) => board.addAll(reader.feed(b).map((d) => d.frame!)),
      connect: (host, port) async {
        if (!reachable) throw StateError('no route');
        connected.add('$host:$port');
        return socket;
      },
      installationHost: _host,
    )..start();
  }

  final cable = StreamController<List<int>>();
  final reader = UsbLinkReader();
  final board = <UsbLinkFrame>[];
  final connected = <String>[];
  final socket = _Socket();
  late final UsbLinkRelay relay;

  Future<void> send(int stream, UsbLinkKind kind, List<int> payload) async {
    cable.add(
      UsbLinkFrame(stream: stream, kind: kind, payload: payload).encode(),
    );
    await pumpEventQueue();
  }
}

void main() {
  test('a stream to the installation on 443 is carried both ways, its bytes untouched', () async {
    final rig = _Rig();
    await rig.send(1, UsbLinkKind.open, utf8.encode('$_host:443'));
    expect(rig.connected, ['$_host:443']);
    final hello = [0x16, 0x03, 0x01, 0x00, 0x2a, 0x00, 0xff];
    await rig.send(1, UsbLinkKind.data, hello);
    expect(rig.socket.sent, [
      hello,
    ], reason: 'the board\'s TLS bytes reach the installation as they are');

    final answer = List<int>.generate(2500, (i) => i % 256);
    rig.socket.fromServer.add(answer);
    await pumpEventQueue();
    final back = [
      for (final f in rig.board.where((f) => f.kind == UsbLinkKind.data))
        ...f.payload,
    ];
    expect(
      back,
      answer,
      reason: 'and the installation\'s back, in frames of at most 1024 bytes',
    );
    expect(rig.board.where((f) => f.kind == UsbLinkKind.data).length, 3);
  });

  test('another host, another port or no port is refused, and nothing is connected', () async {
    final rig = _Rig();
    await rig.send(1, UsbLinkKind.open, utf8.encode('example.com:443'));
    await rig.send(2, UsbLinkKind.open, utf8.encode('$_host:80'));
    await rig.send(3, UsbLinkKind.open, utf8.encode(_host));
    expect(rig.connected, isEmpty);
    expect(rig.board.map((f) => (f.stream, f.kind, utf8.decode(f.payload))), [
      (1, UsbLinkKind.error, UsbLinkRefusals.host),
      (2, UsbLinkKind.error, UsbLinkRefusals.host),
      (3, UsbLinkKind.error, UsbLinkRefusals.host),
    ]);
  });

  test(
    'an installation out of reach is said to the board, as a lost network',
    () async {
      final rig = _Rig(reachable: false);
      await rig.send(1, UsbLinkKind.open, utf8.encode('$_host:443'));
      expect(rig.board.single.kind, UsbLinkKind.error);
      expect(
        utf8.decode(rig.board.single.payload),
        UsbLinkRefusals.unreachable,
      );
      expect(rig.relay.openStreams, 0);
    },
  );

  test('data on a stream never opened is refused', () async {
    final rig = _Rig();
    await rig.send(5, UsbLinkKind.data, [1, 2, 3]);
    expect(
      utf8.decode(rig.board.single.payload),
      UsbLinkRefusals.unknownStream,
    );
  });

  test('the installation closing a stream closes it for the board; the board closing it closes the socket', () async {
    final rig = _Rig();
    await rig.send(1, UsbLinkKind.open, utf8.encode('$_host:443'));
    await rig.socket.fromServer.close();
    await pumpEventQueue();
    expect(rig.board.last.kind, UsbLinkKind.close);
    expect(rig.relay.openStreams, 0);

    final again = _Rig();
    await again.send(2, UsbLinkKind.open, utf8.encode('$_host:443'));
    await again.send(2, UsbLinkKind.close, const []);
    expect(again.socket.closed, isTrue);
    expect(again.relay.openStreams, 0);
  });

  test(
    'the board names itself in its hello; a cable that ends ends every stream',
    () async {
      final rig = _Rig();
      final hellos = <UsbLinkHello>[];
      rig.relay.hellos.listen(hellos.add);
      await rig.send(
        0,
        UsbLinkKind.hello,
        utf8.encode('{"id":"a2fa6c72","fw":"1.4.0"}'),
      );
      expect(hellos.single['id'], 'a2fa6c72');
      await rig.send(1, UsbLinkKind.open, utf8.encode('$_host:443'));
      expect(rig.relay.openStreams, 1);
      await rig.cable.close();
      await pumpEventQueue();
      expect(rig.socket.closed, isTrue);
      expect(rig.relay.openStreams, 0);
    },
  );
}
