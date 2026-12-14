// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4906 -- the relay on a loopback, without a board: a fake cable carries the board's frames, fake sockets stand for the
// installation. A stream to the installation on 443 is accepted, then carried both ways, its bytes untouched; any other
// host or port is refused; one socket per stream however opens race; at most two streams; data before `accepted` refused;
// a stream the installation does not keep up with is closed; bytes without a delimiter and a flood of frames stay bounded;
// a board that answers without the link (its log, another version, a hello naming nobody) is said to predate it.
// Every wait is bounded: a test fails, never hangs.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/devices/data/usb_link_hello.dart';
import 'package:deskilo/core/devices/usb_link_frame.dart';
import 'package:deskilo/core/devices/usb_link_relay.dart';
import 'package:flutter_test/flutter_test.dart';

const _host = 'zwzbynivewivvjmripeb.supabase.co';
const _limit = Duration(seconds: 5);

class _Socket implements UsbLinkSocket {
  _Socket({this.slow = false});

  /// A socket whose writes never finish: the installation does not take the bytes.
  final bool slow;
  final fromServer = StreamController<List<int>>();
  final sent = <List<int>>[];
  bool closed = false;

  @override
  Stream<List<int>> get bytes => fromServer.stream;

  @override
  Future<void> add(List<int> data) {
    sent.add(data);
    return slow ? Completer<void>().future : Future<void>.value();
  }

  @override
  Future<void> close() async => closed = true;
}

class _Rig {
  _Rig({
    this.reachable = true,
    this.slowSockets = false,
    bool held = false,
    bool stalledCable = false,
    bool brokenCable = false,
  }) : _gate = held ? Completer<void>() : null {
    relay = UsbLinkRelay(
      fromBoard: cable.stream,
      toBoard: (b) {
        // a stalled cable takes no byte; a broken one fails every write
        if (stalledCable) return Completer<void>().future;
        if (brokenCable) throw const FileSystemException('cable gone');
        for (final d in reader.feed(b)) {
          board.add(d.frame!);
        }
      },
      connect: (host, port) async {
        if (!reachable) throw StateError('no route');
        // a held rig opens its sockets only once the test lets it: an open stays in progress as long as it holds
        inFlight++;
        if (inFlight > maxInFlight) maxInFlight = inFlight;
        try {
          await _gate?.future;
        } finally {
          inFlight--;
        }
        connected.add('$host:$port');
        final s = _Socket(slow: slowSockets);
        sockets.add(s);
        return s;
      },
      installationHost: _host,
    )..start();
  }

  final bool reachable;
  final bool slowSockets;
  final Completer<void>? _gate;

  /// The sockets held open so far are opened.
  Future<void> release() async {
    _gate?.complete();
    await pumpEventQueue();
  }

  final cable = StreamController<List<int>>();
  final reader = UsbLinkReader();
  final board = <UsbLinkFrame>[];
  final connected = <String>[];

  /// Connects started and not yet returned, now and at most.
  int inFlight = 0;
  int maxInFlight = 0;
  final sockets = <_Socket>[];
  late final UsbLinkRelay relay;

  Future<void> send(int stream, UsbLinkKind kind, List<int> payload) async {
    cable.add(
      UsbLinkFrame(stream: stream, kind: kind, payload: payload).encode(),
    );
    await pumpEventQueue();
  }

  Future<void> open(int stream) =>
      send(stream, UsbLinkKind.open, utf8.encode('$_host:443'));

  List<(int, UsbLinkKind, String)> get said => [
    for (final f in board)
      (
        f.stream,
        f.kind,
        f.kind == UsbLinkKind.data ? '' : utf8.decode(f.payload),
      ),
  ];

  Future<void> close() async {
    await relay.stop();
    await cable.close();
  }
}

void main() {
  late _Rig rig;
  tearDown(() => rig.close().timeout(_limit));

  test('an open to the installation on 443 is accepted, then carried both ways, its bytes untouched', () async {
    rig = _Rig();
    await rig.open(1);
    expect(rig.connected, ['$_host:443']);
    expect(rig.said, [(1, UsbLinkKind.accepted, '')]);
    final hello = [0x16, 0x03, 0x01, 0x00, 0x2a, 0x00, 0xff];
    await rig.send(1, UsbLinkKind.data, hello);
    expect(rig.sockets.single.sent, [
      hello,
    ], reason: "the board's TLS bytes reach the installation as they are");

    final answer = List<int>.generate(2500, (i) => i % 256);
    rig.sockets.single.fromServer.add(answer);
    await pumpEventQueue();
    final back = [
      for (final f in rig.board.where((f) => f.kind == UsbLinkKind.data))
        ...f.payload,
    ];
    expect(
      back,
      answer,
      reason: "and the installation's back, in frames of at most 1024 bytes",
    );
  });

  test('another host, another port or no port is refused, and nothing is connected', () async {
    rig = _Rig();
    await rig.send(1, UsbLinkKind.open, utf8.encode('example.com:443'));
    await rig.send(2, UsbLinkKind.open, utf8.encode('$_host:80'));
    await rig.send(3, UsbLinkKind.open, utf8.encode(_host));
    expect(rig.connected, isEmpty);
    expect(rig.said, [
      (1, UsbLinkKind.error, UsbLinkRefusals.host),
      (2, UsbLinkKind.error, UsbLinkRefusals.host),
      (3, UsbLinkKind.error, UsbLinkRefusals.host),
    ]);
  });

  test('two opens of one stream racing end with exactly one socket', () async {
    rig = _Rig(held: true);
    await rig.open(1);
    await rig.open(1);
    await rig.release();
    expect(rig.sockets, hasLength(1));
    expect(rig.relay.openStreams, 1);
    expect(
      rig.said,
      containsAll([
        (1, UsbLinkKind.error, UsbLinkRefusals.busy),
        (1, UsbLinkKind.accepted, ''),
      ]),
    );
  });

  test('at most two streams; a burst of 300 opens connects two and refuses the rest', () async {
    rig = _Rig();
    for (var s = 0; s < 300; s++) {
      rig.cable.add(
        UsbLinkFrame(
          stream: s % 256,
          kind: UsbLinkKind.open,
          payload: utf8.encode('$_host:443'),
        ).encode(),
      );
    }
    await pumpEventQueue(times: 200);
    expect(rig.sockets.length, lessThanOrEqualTo(UsbLinkRelay.maxStreams));
    expect(rig.relay.openStreams, lessThanOrEqualTo(UsbLinkRelay.maxStreams));
    expect(
      rig.said
          .where(
            (s) => s.$2 == UsbLinkKind.error && s.$3 == UsbLinkRefusals.busy,
          )
          .length,
      300 - 2,
    );
  });

  test(
    'data on a stream never opened, or not yet accepted, is refused',
    () async {
      rig = _Rig(held: true);
      await rig.send(5, UsbLinkKind.data, [1, 2, 3]);
      await rig.open(6);
      await rig.send(6, UsbLinkKind.data, [1]);
      expect(rig.said, [
        (5, UsbLinkKind.error, UsbLinkRefusals.unknownStream),
        (6, UsbLinkKind.error, UsbLinkRefusals.unknownStream),
      ]);
      await rig.release();
    },
  );

  test('a board looping open and close never has more connects in flight than streams', () async {
    rig = _Rig(held: true);
    for (var i = 0; i < 300; i++) {
      await rig.open(1);
      await rig.send(1, UsbLinkKind.close, const []);
    }
    expect(rig.maxInFlight, lessThanOrEqualTo(UsbLinkRelay.maxStreams));
    await rig.release();
    expect(rig.inFlight, 0);
    expect(rig.relay.openStreams, 0);
    expect(rig.sockets.every((s) => s.closed), isTrue);
  });

  test('refusals waiting for the cable are bounded', () async {
    rig = _Rig(stalledCable: true);
    for (var i = 0; i < 1000; i++) {
      await rig.send(9, UsbLinkKind.data, [1]);
    }
    expect(
      rig.relay.pendingOut,
      lessThanOrEqualTo(UsbLinkRelay.maxPendingRefusals),
    );
  });

  test('a cable that cannot be written ends the link', () async {
    rig = _Rig(brokenCable: true);
    await rig.send(9, UsbLinkKind.data, [1]);
    await rig.relay.done.timeout(const Duration(seconds: 5));
  });

  test('a stream closed while its socket is opened keeps no socket', () async {
    rig = _Rig(held: true);
    await rig.open(1);
    await rig.send(1, UsbLinkKind.close, const []);
    await rig.release();
    expect(rig.sockets.single.closed, isTrue);
    expect(rig.relay.openStreams, 0);
  });

  test('a stream the installation does not keep up with is closed past the queue limit, the rest stays bounded', () async {
    rig = _Rig(slowSockets: true);
    await rig.open(1);
    final kb = List<int>.filled(1024, 7);
    for (var i = 0; i < 10000; i++) {
      rig.cable.add(
        UsbLinkFrame(stream: 1, kind: UsbLinkKind.data, payload: kb).encode(),
      );
    }
    await pumpEventQueue(times: 50);
    expect(
      rig.said,
      contains((1, UsbLinkKind.error, UsbLinkRefusals.overflow)),
    );
    expect(rig.sockets.single.closed, isTrue);
    final taken = rig.sockets.single.sent.fold<int>(0, (n, b) => n + b.length);
    expect(
      taken,
      lessThanOrEqualTo(UsbLinkRelay.maxQueued),
      reason: 'no more than the limit was ever held for it',
    );
  });

  test('1 MB without a delimiter is dropped, and the next frame is read', () {
    rig = _Rig();
    final reader = UsbLinkReader()..feed(List<int>.filled(1024 * 1024, 0x41));
    expect(reader.buffered, lessThanOrEqualTo(usbLinkMaxPayload * 2 + 1));
    final read = reader.feed([
      0,
      ...UsbLinkFrame(
        stream: 1,
        kind: UsbLinkKind.close,
        payload: const [],
      ).encode(),
    ]);
    expect(read.last.frame!.kind, UsbLinkKind.close);
  });

  test('the installation closing a stream closes it for the board; the board closing it closes the socket', () async {
    rig = _Rig();
    await rig.open(1);
    await rig.sockets.single.fromServer.close();
    await pumpEventQueue();
    expect(rig.board.last.kind, UsbLinkKind.close);
    expect(rig.relay.openStreams, 0);
    await rig.open(2);
    await rig.send(2, UsbLinkKind.close, const []);
    expect(rig.sockets.last.closed, isTrue);
    expect(rig.relay.openStreams, 0);
  });

  test('a hello that is not JSON, not an object or of another shape names nobody', () {
    List<int> bytes(String text) => utf8.encode(text);
    expect(UsbLinkBoardHello.fromPayload(bytes('not json')), isNull);
    expect(UsbLinkBoardHello.fromPayload(bytes('[1, 2]')), isNull);
    expect(UsbLinkBoardHello.fromPayload(bytes('{"id": 5}')), isNull);
    expect(UsbLinkBoardHello.fromPayload(bytes('{"id": ""}')), isNull);
    final hello = UsbLinkBoardHello.fromPayload(bytes('{"id": "a2fa6c72", "fw": "1.4"}'));
    expect((hello?.id, hello?.firmware), ('a2fa6c72', '1.4'));
  });

  test('the hello names the board for display; a cable that ends ends every stream', () async {
    rig = _Rig();
    final hellos = <UsbLinkBoardHello>[];
    rig.relay.hellos.listen(hellos.add);
    await rig.send(
      0,
      UsbLinkKind.hello,
      utf8.encode('{"id":"a2fa6c72","fw":"1.4.0"}'),
    );
    expect(hellos.single.id, 'a2fa6c72');
    await rig.open(1);
    expect(rig.relay.openStreams, 1);
    await rig.cable.close();
    await pumpEventQueue();
    expect(rig.sockets.single.closed, isTrue);
    expect(rig.relay.openStreams, 0);
  });

  test(
    'an installation out of reach is said to the board, as a lost network',
    () async {
      rig = _Rig(reachable: false);
      await rig.open(1);
      expect(rig.said, [(1, UsbLinkKind.error, UsbLinkRefusals.unreachable)]);
      expect(rig.relay.openStreams, 0);
    },
  );

  group('a board whose firmware predates the link', () {
    Future<int> said(_Rig rig, Future<void> Function() act) async {
      var n = 0;
      rig.relay.outdated.listen((_) => n++);
      await act();
      await pumpEventQueue();
      return n;
    }

    test('its log, with no frame past the bound, is said once', () async {
      rig = _Rig();
      final log = utf8.encode('I (312) boot: ESP-IDF v5.3 2nd stage bootloader\r\n' * 100);
      expect(log.length, greaterThan(UsbLinkRelay.maxUnframed));
      expect(await said(rig, () async {
        rig.cable.add(log);
        rig.cable.add(log);
      }), 1);
    });

    test('a hello naming no board is said', () async {
      rig = _Rig();
      expect(await said(rig, () => rig.send(0, UsbLinkKind.hello, utf8.encode('not json'))), 1);
    });

    test('a whole frame of another version of the link is said', () async {
      rig = _Rig();
      expect(await said(rig, () async => rig.cable.add(_otherVersionHello())), 1);
    });

    test('a board that names itself is not, however much it logs before', () async {
      rig = _Rig();
      expect(await said(rig, () async {
        // a log line, ended by a delimiter as the board ends it before its first frame
        rig.cable.add([...utf8.encode('I (12) boot: short\r\n'), 0]);
        await rig.send(0, UsbLinkKind.hello, utf8.encode('{"id":"a2fa6c72"}'));
        rig.cable.add(List<int>.filled(UsbLinkRelay.maxUnframed * 2, 0x41));
      }), 0);
    });
  });
}

/// A well-formed hello of link version 2: CRC-16/CCITT-FALSE over the body, COBS, a closing 0x00.
List<int> _otherVersionHello() {
  final body = [2, 0, UsbLinkKind.hello.index, 0, 2, 0x7b, 0x7d];
  var c = 0xFFFF;
  for (final b in body) {
    c ^= b << 8;
    for (var i = 0; i < 8; i++) {
      c = (c & 0x8000) != 0 ? ((c << 1) ^ 0x1021) & 0xFFFF : (c << 1) & 0xFFFF;
    }
  }
  final raw = [...body, c >> 8, c & 0xFF];
  final out = <int>[0];
  var at = 0, code = 1;
  for (final b in raw) {
    if (b == 0) {
      out[at] = code;
      at = out.length;
      out.add(0);
      code = 1;
    } else {
      out.add(b);
      code++;
    }
  }
  out[at] = code;
  return [...out, 0];
}
