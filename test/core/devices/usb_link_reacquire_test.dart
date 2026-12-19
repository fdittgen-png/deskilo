// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5125 -- a board this computer hosts is found again by itself, on pseudo-terminals (openpty) opened by their path
// as the app opens a serial port (held for this app alone): each board is a program on the board's end that names
// itself again and again, as the firmware does. The invariant: a hosted board pulled out and plugged back in, on the
// same port or another, or found at the app's next start, is relayed again without a Connect; two boards are each
// relayed once; a port another program holds is never taken and its refusal is kept; a board heard on a second port
// keeps its first; a port opened while looking is given back when the board on it is not hosted here; the installer
// borrows its port and the board it wrote is taken on its link port; the search pauses longer each try within its
// limits and ends. Every wait is bounded: a test fails, never hangs.
@TestOn('mac-os || linux')
library;

import 'package:deskilo/core/devices/board_usb_ids.dart';
import 'package:deskilo/core/devices/device_code.dart';
import 'package:deskilo/core/devices/usb_hosted_boards.dart';
import 'package:deskilo/core/devices/usb_link_host.dart';
import 'package:deskilo/core/devices/usb_port_info.dart';
import 'package:deskilo/core/devices/usb_recovery_waits.dart';
import 'package:deskilo/core/devices/usb_serial_native.dart';
import 'package:deskilo/core/devices/usb_serial_refusal.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/real_async.dart';
import 'pty_boards.dart';

const _limit = Duration(seconds: 10);

/// One second of the search's limits, in the tests: the board names itself every [_helloEvery], well within a
/// [RecoveryWait.hello] of 6.
const _unit = Duration(milliseconds: 10);
const _helloEvery = Duration(milliseconds: 15);

const _a = 'a2fa6c72-0000-4000-8000-00000000000a', _b = 'a2fa6c72-0000-4000-8000-00000000000b';

UsbPortInfo _kind(String path, int vendor, int product) =>
    UsbPortInfo(path: path, vendorId: vendor, productId: product, boards: boardUsbMatches(vendor, product));

void main() {
  final boards = <PtyBoard>[];
  late PtyPorts ports;
  late InMemoryHostedBoardsStore hosted;
  final hosts = <UsbLinkHost>[];
  var waits = RecoveryWaits();

  UsbLinkHost newHost({HostedBoardsStore? store}) {
    final host = UsbLinkHost(
      ports: ports,
      connect: (h, p) async => NullLinkSocket(),
      installationHost: () => 'ref.supabase.co',
      hosted: store ?? hosted,
      recovery: () async => waits,
      unit: _unit,
    );
    hosts.add(host);
    return host;
  }

  setUp(() {
    ports = PtyPorts();
    hosted = InMemoryHostedBoardsStore();
    waits = RecoveryWaits();
  });

  tearDown(() async {
    for (final h in hosts) {
      h.dispose();
    }
    hosts.clear();
    for (final b in boards) {
      b.unplug();
    }
    boards.clear();
    await pumpEventQueue();
  });

  /// A board named [id] plugged in on [path]: a new pseudo-terminal, as a cable plugged in is a new device.
  PtyBoard plug(String path, String id) {
    final board = PtyBoard.open(id, every: _helloEvery);
    boards.add(board);
    ports.present[path] = board;
    return board;
  }

  void pull(String path) => ports.present.remove(path)?.unplug();

  Future<void> named(UsbLinkHost host, String path, String id) => untilReal(
    () => host.boards[path]?.hello?.id == id && !(host.boards[path]?.searching ?? true),
    what: 'board $id relayed on $path',
    timeout: _limit,
  );

  Future<void> connect(UsbLinkHost host, String path, String id) async {
    expect(host.start(path), isTrue);
    await named(host, path, id);
    await untilReal(() => hosted.boards[id] == path, what: 'board $id kept as hosted', timeout: _limit);
  }

  test('a board pulled out and plugged back in on the same port is relayed again, without a Connect', () async {
    final host = newHost();
    plug('/dev/cu.a', _a);
    await connect(host, '/dev/cu.a', _a);

    pull('/dev/cu.a');
    await untilReal(() => host.sought.containsKey(_a), what: 'the board looked for', timeout: _limit);
    expect(host.boards, isEmpty);

    plug('/dev/cu.a', _a);
    await named(host, '/dev/cu.a', _a);
    expect(host.sought, isEmpty);
  });

  test('a board back on another port (renumbered) is relayed there, and kept with its new port', () async {
    final host = newHost();
    plug('/dev/cu.a', _a);
    await connect(host, '/dev/cu.a', _a);
    pull('/dev/cu.a');
    await untilReal(() => host.sought.containsKey(_a), what: 'the board looked for', timeout: _limit);

    plug('/dev/cu.renumbered', _a);
    await named(host, '/dev/cu.renumbered', _a);
    await untilReal(() => hosted.boards[_a] == '/dev/cu.renumbered', what: 'the new port kept', timeout: _limit);
  });

  test('two boards pulled out and plugged back in swapped are each relayed once, on its new port', () async {
    final host = newHost();
    plug('/dev/cu.a', _a);
    plug('/dev/cu.b', _b);
    await connect(host, '/dev/cu.a', _a);
    await connect(host, '/dev/cu.b', _b);
    pull('/dev/cu.a');
    pull('/dev/cu.b');
    await untilReal(() => host.sought.length == 2, what: 'both boards looked for', timeout: _limit);

    plug('/dev/cu.a', _b);
    plug('/dev/cu.b', _a);
    await named(host, '/dev/cu.a', _b);
    await named(host, '/dev/cu.b', _a);
    expect(host.boards.length, 2);
    expect(host.sought, isEmpty);
  });

  test('the app started again looks for the boards it hosted and relays them, without a Connect', () async {
    hosted = InMemoryHostedBoardsStore({_a: '/dev/cu.was'});
    plug('/dev/cu.now', _a);
    final host = newHost();
    await named(host, '/dev/cu.now', _a);
    expect(hosted.boards, {_a: '/dev/cu.now'});
  });

  test('a board the person stopped is no longer hosted: never looked for, never resumed', () async {
    final host = newHost();
    plug('/dev/cu.a', _a);
    await connect(host, '/dev/cu.a', _a);
    await host.stop('/dev/cu.a');
    expect(hosted.boards, isEmpty);
    expect(host.sought, isEmpty);
    final again = newHost();
    await pumpEventQueue();
    expect(again.boards, isEmpty);
  });

  test('a port another program holds is never taken: its refusal is kept, and it is taken once let go', () async {
    hosted = InMemoryHostedBoardsStore({_a: '/dev/cu.a'});
    final board = plug('/dev/cu.a', _a);
    final other = PosixSerialPorts().open(board.tty); // a serial monitor holding the port
    final host = newHost();
    await untilReal(
      () => host.problems['/dev/cu.a'] == UsbSerialProblem.inUse,
      what: 'the port refused as in use',
      timeout: _limit,
    );
    expect(host.boards, isEmpty);
    expect(host.start('/dev/cu.a'), isFalse, reason: 'a Connect does not take it either');

    await other.close();
    await named(host, '/dev/cu.a', _a);
    expect(host.problems, isEmpty);
  });

  test('a board heard on a second port keeps its first: never two relays on one board', () async {
    final host = newHost();
    plug('/dev/cu.a', _a);
    plug('/dev/cu.twin', _a);
    await connect(host, '/dev/cu.a', _a);
    expect(host.start('/dev/cu.twin'), isTrue);
    await untilReal(() => !host.boards.containsKey('/dev/cu.twin'), what: 'the second port let go', timeout: _limit);
    expect([for (final b in host.boards.values) b.hello?.id], [_a]);
  });

  test('a port opened while looking is given back when the board on it is not hosted here', () async {
    final host = newHost();
    plug('/dev/cu.a', _a);
    await connect(host, '/dev/cu.a', _a);
    final stranger = plug('/dev/cu.s', _b);
    pull('/dev/cu.a');
    await untilReal(() => ports.opened.contains('/dev/cu.s'), what: 'the other port tried', timeout: _limit);
    await untilReal(() => !host.boards.containsKey('/dev/cu.s'), what: 'the other port given back', timeout: _limit);
    // given back: another program may open it now
    await PosixSerialPorts().open(stranger.tty).close();
    expect(hosted.boards.keys, [_a]);
  });

  test("a board's flash bridge is never searched when its link runs on the board's own USB", () async {
    final host = newHost();
    plug('/dev/cu.a', _a);
    await connect(host, '/dev/cu.a', _a);
    pull('/dev/cu.a');
    // a port that can only be the P4's flash bridge: its link is on its own USB, never there
    plug('/dev/cu.bridge', _a);
    ports.kinds['/dev/cu.bridge'] = const UsbPortInfo(
      path: '/dev/cu.bridge',
      boards: [(profile: BoardProfile.crowpanelP4, role: BoardUsbRole.flashUart)],
    );
    plug('/dev/cu.own', _a);
    ports.kinds['/dev/cu.own'] = _kind('/dev/cu.own', 0x303a, 0x1001);
    await named(host, '/dev/cu.own', _a);
    expect(ports.opened, isNot(contains('/dev/cu.bridge')));
  });

  group('the installer', () {
    test('borrows its port; the board it wrote is taken on its own USB as it starts, without a Connect', () async {
      final host = newHost();
      plug('/dev/cu.flash', _b); // the bridge: the board says nothing there once written
      ports.kinds['/dev/cu.flash'] = _kind('/dev/cu.flash', 0x1a86, 0x7523);
      final written = await host.lend('/dev/cu.flash', () async {
        // nothing else holds the port while the installer writes the board
        final port = ports.open('/dev/cu.flash');
        expect(host.boards, isEmpty);
        await port.close();
        // the board restarts: its own USB comes up as a new port
        pull('/dev/cu.flash');
        plug('/dev/cu.native', _a);
        ports.kinds['/dev/cu.native'] = _kind('/dev/cu.native', 0x303a, 0x1001);
        return true;
      }, adopt: BoardProfile.crowpanelP4);
      expect(written, isTrue);
      await named(host, '/dev/cu.native', _a);
      expect(host.boards.containsKey('/dev/cu.flash'), isFalse);
      await untilReal(() => hosted.boards[_a] == '/dev/cu.native', what: 'the written board hosted', timeout: _limit);
    });

    test('a board without its own USB is taken back on the port it was written on', () async {
      final host = newHost();
      plug('/dev/cu.flash', _a);
      ports.kinds['/dev/cu.flash'] = _kind('/dev/cu.flash', 0x1a86, 0x7523);
      await host.lend('/dev/cu.flash', () async => null, adopt: BoardProfile.e32r40t);
      await named(host, '/dev/cu.flash', _a);
    });

    test('that fails releases the port, takes no board, and looks again for a board hosted there', () async {
      final host = newHost();
      final board = plug('/dev/cu.a', _a);
      await connect(host, '/dev/cu.a', _a);
      await expectLater(
        host.lend('/dev/cu.a', () async => throw StateError('the board did not answer'), adopt: BoardProfile.e32r40t),
        throwsStateError,
      );
      // released, and the board hosted there is relayed again
      await named(host, '/dev/cu.a', _a);
      expect(board.unplugged, isFalse);
    });
  });

  group('the search', () {
    test('pauses longer each try, never longer than its longest pause', () {
      final w = RecoveryWaits(const {RecoveryWait.first: 2, RecoveryWait.longest: 30});
      expect([for (var i = 0; i < 6; i++) w.pause(i).inSeconds], [2, 4, 8, 16, 30, 30]);
      expect(w.pause(1000).inSeconds, 30);
    });

    test('ends at its limit: the board is said not found, and no more tries are made', () async {
      waits = RecoveryWaits(const {RecoveryWait.first: 1, RecoveryWait.longest: 5, RecoveryWait.giveUp: 1});
      final host = newHost();
      plug('/dev/cu.a', _a);
      await connect(host, '/dev/cu.a', _a);
      pull('/dev/cu.a');
      await untilReal(() => host.sought[_a]?.gaveUp ?? false, what: 'the search ended', timeout: _limit);
      final tries = host.sought[_a]!.tries;
      // a minute of 10 ms seconds is 600 ms; a pause is at least 10 ms
      expect(tries, inInclusiveRange(1, 60));
      plug('/dev/cu.a', _a);
      await pumpEventQueue(times: 50);
      expect(host.sought[_a]!.tries, tries, reason: 'no try after the end');
      expect(host.boards, isEmpty);
      host.forget(_a);
      expect(host.sought, isEmpty);
      expect(hosted.boards, isEmpty);
    });
  });
}
