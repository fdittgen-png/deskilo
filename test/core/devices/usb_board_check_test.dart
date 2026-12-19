// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5124 -- the check before a code, on a loopback through pseudo-terminals (openpty): each board is a program on the
// board's end of a pair that names itself and answers the app's challenge as told; the app's end is the port this
// computer hosts it on, relayed as in the app. A board that proves the QR is verified, then the installation must
// answer; a wrong answer, an absent one and a stale one are told apart; of two boards only the one scanned is taken; a
// board unplugged before the check is not there, and the wait for a board to take its code ends however it ends. Every
// wait is bounded: a test fails, never hangs.
@TestOn('mac-os || linux')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:deskilo/core/devices/board_proof.dart';
import 'package:deskilo/core/devices/device_board.dart';
import 'package:deskilo/core/devices/device_code.dart';
import 'package:deskilo/core/devices/pairing_waits.dart';
import 'package:deskilo/core/devices/usb_board_check.dart';
import 'package:deskilo/core/devices/usb_link_frame.dart';
import 'package:deskilo/core/devices/usb_link_host.dart';
import 'package:deskilo/core/devices/usb_link_relay.dart';
import 'package:deskilo/core/devices/usb_serial.dart';
import 'package:deskilo/core/devices/usb_serial_native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/real_async.dart';

const _host = 'ref.supabase.co';
const _limit = Duration(seconds: 5);
const _scanned = (id: '11111111-1111-4111-8111-111111111111', hash: 'ab12cd34' '00000000000000000000000000000000000000000000000000000000');
const _other = (id: 'a2fa6c72-0000-4000-8000-00000000beef', hash: '5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c5c');

/// Short waits: a silent board ends the check in a second.
const _waits = PairingWaits(handshakeSeconds: 1, reachSeconds: 1, claimSeconds: 1);

final _code = (readDeviceCode(
  'deskilo-device:v1?id=${_scanned.id}&board=elecrow_p4_101_v1&fw=1.4.0&fp=AB12-CD34&h=${_scanned.hash}',
) as DeviceCodeOk).code;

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

/// How a board answers the app's challenge.
enum _Answer { right, wrong, silent, stale, elsewhere }

/// A board on the board's end of a pseudo-terminal: it says its hello, then answers each challenge as [answer] says.
class _Board {
  _Board(this.fd, {required this.id, required this.hash, this.answer = _Answer.right});

  final int fd;
  final String id, hash;
  final _Answer answer;
  final _reader = UsbLinkReader();
  Timer? _poll;
  int challenges = 0;
  bool unplugged = false;

  void start() {
    _write(UsbLinkFrame(stream: 0, kind: UsbLinkKind.hello, payload: utf8.encode('{"id":"$id","fw":"1.4.0"}')).encode());
    _poll = Timer.periodic(const Duration(milliseconds: 5), (_) => _drain());
  }

  void _drain() {
    final c = PosixLibc.instance;
    final buf = c.malloc(4096);
    try {
      final n = c.read(fd, buf, 4096);
      if (n <= 0) return;
      for (final d in _reader.feed(buf.asTypedList(n))) {
        if (d.frame case final f? when f.kind == UsbLinkKind.challenge) _answer(f.payload);
      }
    } finally {
      c.free(buf);
    }
  }

  void _answer(List<int> challenge) {
    challenges++;
    final host = answer == _Answer.elsewhere ? 'other.example.org' : _host;
    final asked = answer == _Answer.stale ? [...challenge.reversed] : challenge;
    final mac = answer == _Answer.wrong ? 'ff' * 32 : boardProofMac(challenge: asked, id: id, host: host, secretHash: hash);
    if (answer == _Answer.silent) return;
    final json = '{"c":"${boardChallengeHex(asked)}","id":"$id","host":"$host","mac":"$mac"}';
    _write(UsbLinkFrame(stream: 0, kind: UsbLinkKind.proof, payload: utf8.encode(json)).encode());
  }

  void _write(List<int> data) {
    final c = PosixLibc.instance;
    final buf = c.malloc(data.length);
    buf.asTypedList(data.length).setAll(0, data);
    c
      ..write(fd, buf, data.length)
      ..free(buf);
  }

  /// The cable pulled: the board's end closes, so the app's end reads its end.
  void unplug() {
    _poll?.cancel();
    if (!unplugged) PosixLibc.instance.close(fd);
    unplugged = true;
  }
}

/// This computer's ports: each a pseudo-terminal's app end, or a port another app holds.
class _Ports implements UsbSerialPorts {
  final ports = <String, PosixSerialPort>{};
  final held = <String>{};

  @override
  List<String> list() => [...ports.keys, ...held]..sort();

  @override
  UsbSerialPort open(String path) => held.contains(path) ? throw FileSystemException('busy', path) : ports[path]!;
}

class _Socket implements UsbLinkSocket {
  @override
  Stream<List<int>> get bytes => const Stream.empty();

  @override
  Future<void> add(List<int> data) async {}

  @override
  Future<void> close() async {}
}

/// How the installation answers this computer.
enum _Reach { answers, fails, hangs }

void main() {
  final boards = <_Board>[];
  final ports = _Ports();
  var reach = _Reach.answers;
  late UsbLinkHost host;

  setUp(() {
    reach = _Reach.answers;
    ports.ports.clear();
    ports.held.clear();
    host = UsbLinkHost(
      ports: ports,
      connect: (h, p) => switch (reach) {
        _Reach.answers => Future.value(_Socket()),
        _Reach.fails => Future.error(const SocketException('no route')),
        _Reach.hangs => Completer<UsbLinkSocket>().future,
      },
      installationHost: () => _host,
    );
  });

  tearDown(() async {
    host.dispose();
    for (final b in boards) {
      b.unplug();
    }
    boards.clear();
    await pumpEventQueue();
  });

  /// A board plugged into this computer on [path], connected and named by its hello.
  Future<_Board> plug(String path, {String id = '', String hash = '', _Answer answer = _Answer.right}) async {
    final c = PosixLibc.instance;
    final fds = c.malloc(8).cast<Int32>();
    expect(_openpty()(fds, fds + 1, nullptr, nullptr, nullptr), 0);
    final boardFd = fds[0], appFd = fds[1];
    c.free(fds.cast());
    expect(c.makeRaw(appFd) && c.makeRaw(boardFd) && c.makeNonBlocking(boardFd), isTrue);
    ports.ports[path] = PosixSerialPort.ofDescriptor(path, appFd);
    final board = _Board(
      boardFd,
      id: id.isEmpty ? _scanned.id : id,
      hash: hash.isEmpty ? _scanned.hash : hash,
      answer: answer,
    )..start();
    boards.add(board);
    expect(host.start(path), isTrue);
    await untilReal(() => host.boards[path]?.hello != null, what: 'the board on $path naming itself', timeout: _limit);
    return board;
  }

  Future<UsbBoardCheck> check() => checkUsbBoard(host: host, code: _code, waits: _waits).timeout(_limit);

  test('a board that proves the QR is verified, then the installation answers: its port', () async {
    final board = await plug('/dev/pty-a');
    expect(await check(), (path: '/dev/pty-a', stop: null));
    expect(board.challenges, 1);
  });

  test('a wrong answer is refused, an absent one and a stale one time out', () async {
    final wrong = await plug('/dev/pty-a', answer: _Answer.wrong);
    expect((await check()).stop, PairingStop.refused);
    wrong.unplug();
    await untilReal(() => host.boards.isEmpty, what: 'the wrong board leaving', timeout: _limit);
    await plug('/dev/pty-b', answer: _Answer.silent);
    expect((await check()).stop, PairingStop.timedOut);
  });

  test('an answer to another challenge than the one just sent is not taken: the check times out', () async {
    await plug('/dev/pty-a', answer: _Answer.stale);
    expect((await check()).stop, PairingStop.timedOut);
  });

  test('a board set up for another installation is refused', () async {
    await plug('/dev/pty-a', answer: _Answer.elsewhere);
    expect((await check()).stop, PairingStop.refused);
  });

  test('two boards: only the board scanned is taken; another board is no answer for it', () async {
    await plug('/dev/pty-a', id: _other.id, hash: _other.hash);
    await plug('/dev/pty-b');
    expect(await check(), (path: '/dev/pty-b', stop: null));
  });

  test('two boards, neither the one scanned: it is not connected through this computer', () async {
    await plug('/dev/pty-a', id: _other.id, hash: _other.hash);
    expect((await check()).stop, PairingStop.noRelay);
  });

  test('a board claiming the scanned id without its secret is refused', () async {
    await plug('/dev/pty-a', hash: _other.hash);
    expect((await check()).stop, PairingStop.refused);
  });

  test('unplugged before the check: no board here; a port another app holds is said busy', () async {
    final board = await plug('/dev/pty-a');
    board.unplug();
    await untilReal(() => host.boards.isEmpty, what: 'the unplugged board leaving', timeout: _limit);
    expect((await check()).stop, PairingStop.noRelay);
    ports.held.add('/dev/pty-held');
    expect(host.start('/dev/pty-held'), isFalse);
    expect(host.busy, {'/dev/pty-held'});
    expect((await check()).stop, PairingStop.portBusy);
  });

  test('the installation failing or not answering in time stops the check for that reason', () async {
    await plug('/dev/pty-a');
    reach = _Reach.fails;
    expect((await check()).stop, PairingStop.serverFailure);
    reach = _Reach.hangs;
    expect((await check()).stop, PairingStop.timedOut);
  });

  test('a computer that hosts no board sends the owner to the device the board is plugged into', () async {
    final none = UsbLinkHost(ports: null, connect: null, installationHost: () => _host);
    addTearDown(none.dispose);
    expect((await checkUsbBoard(host: none, code: _code, waits: _waits)).stop, PairingStop.otherDevice);
  });

  test('a retry after a silent board succeeds once the board answers', () async {
    final silent = await plug('/dev/pty-a', answer: _Answer.silent);
    expect((await check()).stop, PairingStop.timedOut);
    silent.unplug();
    await untilReal(() => host.boards.isEmpty, what: 'the silent board leaving', timeout: _limit);
    await plug('/dev/pty-b');
    expect(await check(), (path: '/dev/pty-b', stop: null));
  });

  group('the wait for the board to take its code', () {
    const taken = TillBoard(
      id: 'b1',
      tillId: 't1',
      tillName: 'Front counter',
      deviceId: '11111111-1111-4111-8111-111111111111',
      profile: BoardProfile.crowpanelP4,
      fingerprint: 'AB12-CD34',
      firmware: '1.4.0',
      status: TillBoardStatus.pendingApproval,
    );

    test('taken once the board is listed, whatever became of its cable after', () async {
      var reads = 0;
      final claim = await waitForClaim(
        boards: () async => ++reads < 2 ? const [] : const [taken],
        deviceId: _scanned.id.toUpperCase(),
        within: const Duration(seconds: 30),
        cancelled: () => false,
      ).timeout(const Duration(seconds: 10));
      expect(claim, PairingClaim.taken);
    });

    test('unplugged before it took its code: the wait ends at its limit, said timed out', () async {
      expect(
        await waitForClaim(boards: () async => const [], deviceId: _scanned.id, within: Duration.zero, cancelled: () => false),
        PairingClaim.timedOut,
      );
    });

    test('a server that fails to the end is said; a wait stopped is cancelled', () async {
      expect(
        await waitForClaim(
          boards: () => Future.error(const SocketException('down')),
          deviceId: _scanned.id,
          within: Duration.zero,
          cancelled: () => false,
        ),
        PairingClaim.serverFailure,
      );
      expect(
        await waitForClaim(boards: () async => const [], deviceId: _scanned.id, within: _limit, cancelled: () => true),
        PairingClaim.cancelled,
      );
    });
  });
}
