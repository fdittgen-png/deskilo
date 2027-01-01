// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5127 -- an install is finished only once the board it wrote works, on pseudo-terminals opened as the app opens a
// serial port: the board is written (the fake ROM loader on the lent port), restarts, and comes up on its own USB
// port, where it says hello, where it stands, and that its first screen is drawn. The invariants: done only on the SAME
// board's ready hello, with the use and settings' revision written; another board is refused; a sign that does not
// come ends its wait in words; an interrupted wait resumes without writing again; the backup is deleted once the board
// is ready, and when the board is forgotten. Every wait is bounded: a test fails, never hangs (made-up values only).
@TestOn('mac-os || linux')
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:deskilo/core/devices/board_readiness.dart';
import 'package:deskilo/core/devices/board_ready_waits.dart';
import 'package:deskilo/core/devices/board_setup.dart';
import 'package:deskilo/core/devices/data/firmware_package_json.dart';
import 'package:deskilo/core/devices/device_code.dart' show BoardProfile;
import 'package:deskilo/core/devices/esp_rom/board_install.dart';
import 'package:deskilo/core/devices/esp_rom/board_install_journal.dart';
import 'package:deskilo/core/devices/esp_rom/board_settings.dart';
import 'package:deskilo/core/devices/esp_rom/esp_rom_loader.dart';
import 'package:deskilo/core/devices/usb_link_host.dart';
import 'package:deskilo/core/devices/usb_recovery_waits.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/board_flash_doubles.dart';
import '../../helpers/board_install_doubles.dart';
import '../../helpers/real_async.dart';
import 'fake_esp32.dart';
import 'pty_boards.dart';

const _limit = Duration(seconds: 10);
const _unit = Duration(milliseconds: 10);
const _helloEvery = Duration(milliseconds: 15);
const _p4 = 'elecrow_p4_101_v1';
const _a = 'a2fa6c72-0000-4000-8000-00000000000a', _b = 'a2fa6c72-0000-4000-8000-00000000000b';

final _image = programImage(8192, 1);
final _table = partitionTableImage(partitionsOf(BoardProfile.crowpanelP4));
final _files = {'partition-table.bin': _table, 'deskilo_till.bin': _image};

BoardInstallJob _job({BoardAction action = BoardAction.install, String? knownVersion}) => (
  action: action,
  package: readFirmwarePackage(
    jsonEncode({
      'format': 1,
      'profile': _p4,
      'chip': 'esp32p4',
      'version': '1.5.0',
      ...p4FlashFields,
      'images': [
        {'offset': 0x8000, 'file': 'partition-table.bin', 'size': _table.length, 'sha256': sha256.convert(_table).toString()},
        {'offset': 0x20000, 'file': 'deskilo_till.bin', 'size': _image.length, 'sha256': sha256.convert(_image).toString()},
      ],
    }),
  ),
  files: _files,
  boardProfile: _p4,
  settings: action == BoardAction.install
      ? const BoardSettings(
          role: BoardRole.till,
          language: 'en',
          networks: [],
          server: 'https://example.invalid',
          publicKey: 'public-test-key',
          needsNetwork: false,
          revision: 7,
        )
      : null,
  knownVersion: knownVersion,
);

/// The waits, in units of [_unit]: room for the search to find the board, short for the last sign.
final _waits = ReadyWaits(const {ReadyWait.hello: 300, ReadyWait.state: 100, ReadyWait.ready: 50});

void main() {
  final boards = <PtyBoard>[];
  final hosts = <UsbLinkHost>[];
  late PtyPorts ports;
  late InMemoryBoardInstallJournal journal;
  late InMemoryBoardBackups backups;
  late FakeEsp32 rom;

  UsbLinkHost newHost() {
    final host = UsbLinkHost(
      ports: ports,
      connect: (h, p) async => NullLinkSocket(),
      installationHost: () => 'ref.supabase.co',
      hosted: InMemoryHostedBoardsStore(),
      recovery: () async => RecoveryWaits(),
      unit: _unit,
    );
    hosts.add(host);
    return host;
  }

  /// [opening] runs as the installer opens the port (the board on it goes into its loader).
  BoardSetup setup(UsbLinkHost host, {ReadyWaits? waits, void Function()? opening}) => BoardSetup(
    host: host,
    open: (_) {
      opening?.call();
      return (serial: rom, close: () async {});
    },
    journal: journal,
    backups: backups,
    waits: () async => waits ?? _waits,
    now: () => DateTime(2026, 12, 18, 9),
    unit: _unit,
    backupBytes: 4096,
  );

  /// The board, restarted, on its own USB port [path]: it names itself as [id] and says [extra].
  PtyBoard comesUp(String path, String id, [Map<String, Object?> extra = const {}]) {
    final board = PtyBoard.open(id, every: _helloEvery)..extra = extra;
    boards.add(board);
    ports.present[path] = board;
    return board;
  }

  setUp(() {
    ports = PtyPorts();
    journal = InMemoryBoardInstallJournal();
    backups = InMemoryBoardBackups();
    rom = FakeEsp32(p4: true);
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

  BoardSetupEvents events(List<BoardInstallStep> steps) =>
      BoardSetupEvents(step: steps.add, ask: (
        model: (models, chip) async => fail('the P4 is the only model of its chip'),
        erase: (held) async => fail('a board never written holds nothing'),
        payment: (id) async => null,
      ));

  test('done once the same board says hello, where it stands, and ready on the use and settings written', () async {
    final host = newHost();
    final steps = <BoardInstallStep>[];
    final running = setup(host).run('/dev/cu.flash', _job(), events(steps));
    await untilReal(() => rom.restarts == 1, what: 'the board written and restarted', timeout: _limit);
    final board = comesUp('/dev/cu.native', _a);
    await untilReal(() => steps.contains(BoardInstallStep.waitingState), what: 'its hello heard', timeout: _limit);
    board.extra = {'link': 'enroll'};
    await untilReal(() => steps.contains(BoardInstallStep.waitingReady), what: 'where it stands heard', timeout: _limit);
    board.extra = {'link': 'enroll', 'ready': {'role': 'till', 'rev': 7}};
    await running.timeout(_limit);
    expect(steps.skipWhile((s) => s != BoardInstallStep.restarting).toList(), [
      BoardInstallStep.restarting,
      BoardInstallStep.waitingHello,
      BoardInstallStep.waitingState,
      BoardInstallStep.waitingReady,
      BoardInstallStep.done,
    ]);
    // finished: not resumed, remembered with its id, and its backup deleted
    expect(journal.open, isEmpty);
    expect(journal.done['c0:de:78:90:ab:cd'], (version: '1.5.0', boardId: _a));
    expect(backups.kept, isEmpty);
  });

  test('another board than the one expected is refused', () async {
    final host = newHost();
    // the board said who it was before the write: the same id is waited for
    comesUp('/dev/cu.flash', _a);
    expect(host.start('/dev/cu.flash'), isTrue);
    await untilReal(() => host.boards['/dev/cu.flash']?.hello?.id == _a, what: 'the board named', timeout: _limit);
    // the board leaves its port as it is written: its link comes up on its own USB after the restart
    final running = setup(host, opening: () => ports.present.remove('/dev/cu.flash')?.unplug())
        .run('/dev/cu.flash', _job(), events([]));
    await untilReal(() => rom.restarts == 1, what: 'the board written and restarted', timeout: _limit);
    comesUp('/dev/cu.native', _b, {'link': 'enroll', 'ready': {'role': 'till', 'rev': 7}});
    await expectLater(
      running.timeout(_limit),
      throwsA(isA<BoardNotReady>()
          .having((e) => e.problem, 'problem', BoardNotReadyProblem.otherBoard)
          .having((e) => e.said, 'said', _b)),
    );
    expect(journal.open['/dev/cu.flash']!.restarted, isTrue);
  });

  test('a board that never says it is ready ends its wait in words, and the write is kept to resume', () async {
    final host = newHost();
    final running = setup(host).run('/dev/cu.flash', _job(), events([]));
    await untilReal(() => rom.restarts == 1, what: 'the board written and restarted', timeout: _limit);
    comesUp('/dev/cu.native', _a, {'link': 'pending'});
    await expectLater(
      running.timeout(_limit),
      throwsA(isA<BoardNotReady>()
          .having((e) => e.wait, 'wait', ReadyWait.ready)
          .having((e) => e.problem, 'problem', BoardNotReadyProblem.timedOut)),
    );
    expect(journal.open['/dev/cu.flash']!.restarted, isTrue);
    expect(backups.kept, hasLength(1));
  });

  test('a board ready on settings older than the ones written is said so', () async {
    final host = newHost();
    final running = setup(host).run('/dev/cu.flash', _job(), events([]));
    await untilReal(() => rom.restarts == 1, what: 'the board written and restarted', timeout: _limit);
    comesUp('/dev/cu.native', _a, {'link': 'enroll', 'ready': {'role': 'till', 'rev': 3}});
    await expectLater(
      running.timeout(_limit),
      throwsA(isA<BoardNotReady>().having((e) => e.problem, 'problem', BoardNotReadyProblem.otherRevision).having((e) => e.said, 'said', '3')),
    );
  });

  test('a wait that stopped resumes without writing the board again', () async {
    final host = newHost();
    final first = setup(host).run('/dev/cu.flash', _job(), events([]));
    await untilReal(() => rom.restarts == 1, what: 'the board written and restarted', timeout: _limit);
    final board = comesUp('/dev/cu.native', _a, {'link': 'enroll'});
    await expectLater(first.timeout(_limit), throwsA(isA<BoardNotReady>()));
    // the board that came up named itself: the wait resumed waits for it
    expect(journal.open['/dev/cu.flash']!.boardId, _a);
    final written = rom.count(EspOp.flashBegin);

    board.extra = {'link': 'enroll', 'ready': {'role': 'till', 'rev': 7}};
    final steps = <BoardInstallStep>[];
    await setup(host).run('/dev/cu.flash', _job(), events(steps)).timeout(_limit);
    expect(rom.count(EspOp.flashBegin), written);
    expect(rom.restarts, 1);
    expect(steps, isNot(contains(BoardInstallStep.writing)));
    expect(steps.last, BoardInstallStep.done);
    expect(journal.open, isEmpty);
    expect(backups.kept, isEmpty);
  });

  test('a write given up keeps its backup, and a board forgotten takes it along (#5257)', () async {
    final host = newHost();
    final running = setup(host).run('/dev/cu.flash', _job(), events([]));
    await untilReal(() => rom.restarts == 1, what: 'the board written and restarted', timeout: _limit);
    comesUp('/dev/cu.native', _a, {'link': 'enroll'});
    await expectLater(running.timeout(_limit), throwsA(isA<BoardNotReady>()));
    // the id is known once the board was heard after a write of a board that named itself before: here, given up by port
    expect(backups.kept, hasLength(1));
    await setup(host).drop('/dev/cu.flash');
    expect(journal.open, isEmpty);
    expect(backups.kept.keys, [journal.unproven.values.single.backup]);
    await setup(host).works(journal.unproven.values.single);
    expect(backups.kept, isEmpty);

    await journal.keep(const BoardInstallRecord(
      port: '/dev/cu.other', action: BoardAction.install, profile: _p4, version: '1.5.0', mac: 'm', backup: 'kept.bin', boardId: _b,
    ));
    backups.kept['kept.bin'] = Uint8List(4);
    backups.keptAt['kept.bin'] = DateTime(2026, 12, 18);
    await setup(host).forgetBoard(_b);
    expect(backups.kept, isEmpty);
    expect(journal.open, isEmpty);
  });

  test('backups left behind longer than this device keeps them are deleted at the next install', () async {
    backups.kept['old.bin'] = Uint8List(4);
    backups.keptAt['old.bin'] = DateTime(2026, 12, 2);
    final host = newHost();
    // kept 16 days, past the 7 this device keeps by default
    final running = setup(host).run('/dev/cu.flash', _job(), events([]));
    await untilReal(() => rom.restarts == 1, what: 'the board written and restarted', timeout: _limit);
    expect(backups.kept.containsKey('old.bin'), isFalse);
    comesUp('/dev/cu.native', _a, {'link': 'enroll', 'ready': {'role': 'till', 'rev': 7}});
    await running.timeout(_limit);
  });

  test('a configuration is done once the board is ready on its new use', () async {
    final host = newHost();
    final board = comesUp('/dev/cu.native', _a, {'link': 'selling', 'ready': {'role': 'auto', 'rev': 7}});
    expect(host.start('/dev/cu.native'), isTrue);
    await untilReal(() => host.boards['/dev/cu.native']?.hello?.ready != null, what: 'the board ready', timeout: _limit);
    final steps = <BoardInstallStep>[];
    final running = setup(host).configure('/dev/cu.native', (boardId: _a, role: 'kiosk', revision: null), events(steps));
    await untilReal(() => steps.contains(BoardInstallStep.waitingReady), what: 'the wait for its new use', timeout: _limit);
    board.extra = {'link': 'selling', 'ready': {'role': 'kiosk', 'rev': 7}};
    await running.timeout(_limit);
    expect(steps.last, BoardInstallStep.done);
  });

  test('a configuration the board does not take says the use it is on', () async {
    final host = newHost();
    comesUp('/dev/cu.native', _a, {'link': 'selling', 'ready': {'role': 'till', 'rev': 7}});
    expect(host.start('/dev/cu.native'), isTrue);
    await untilReal(() => host.boards['/dev/cu.native']?.hello?.ready != null, what: 'the board ready', timeout: _limit);
    await expectLater(
      setup(host).configure('/dev/cu.native', (boardId: _a, role: 'kiosk', revision: null), events([])).timeout(_limit),
      throwsA(isA<BoardNotReady>().having((e) => e.problem, 'problem', BoardNotReadyProblem.otherRole).having((e) => e.said, 'said', 'till')),
    );
  });
}
