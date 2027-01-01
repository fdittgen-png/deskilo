// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5257 -- the way back: a board on Wi-Fi keeps the backup of what it held until the server heard it with the firmware
// written, or the person says it works; Restore writes that backup, reads it back and restarts the board. Refused, with
// nothing written: without the backup's key, on another board, and when the board took a payment or sales since, known
// to the server or only to the board. What the board holds now is kept first when it cannot be read (made-up values
// only).
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:deskilo/core/devices/board_ready_waits.dart';
import 'package:deskilo/core/devices/board_setup.dart';
import 'package:deskilo/core/devices/data/firmware_package_json.dart';
import 'package:deskilo/core/devices/device_code.dart';
import 'package:deskilo/core/devices/esp_rom/board_backup.dart';
import 'package:deskilo/core/devices/esp_rom/board_install.dart';
import 'package:deskilo/core/devices/esp_rom/board_install_journal.dart';
import 'package:deskilo/core/devices/esp_rom/esp_rom_loader.dart';
import 'package:deskilo/core/devices/esp_rom/firmware_package.dart';
import 'package:deskilo/core/devices/usb_link_host.dart';
import 'package:deskilo/core/devices/usb_serial_refusal.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/board_flash_doubles.dart';
import '../../helpers/board_install_doubles.dart';
import 'fake_esp32.dart';

const _port = '/dev/cu.usbserial-0001';
const _mac = '24:0a:c4:12:34:56';
const _ideaspark = 'ideaspark_st7789_v1';
const _attemptsAt = 0x360000, _journalAt = 0x366000;

Map<String, Uint8List> _files(int seed) => {
  'bootloader.bin': programImage(5000, 1 + seed),
  'partition-table.bin': partitionTableImage(partitionsOf(BoardProfile.ideaspark)),
  'deskilo_till.bin': programImage(40000, 3 + seed),
};

BoardInstallJob _job({BoardAction action = BoardAction.update, String version = '1.6.0', String? known = '1.5.0', int seed = 9}) => (
  action: action,
  package: readFirmwarePackage(
    jsonEncode({
      'format': 1,
      'profile': _ideaspark,
      'chip': 'esp32',
      'version': version,
      ...flashFields,
      'images': [
        for (final ((name, bytes), at) in [
          for (final (i, e) in _files(seed).entries.indexed) ((e.key, e.value), const [0x1000, 0x8000, 0x20000][i]),
        ])
          {'offset': at, 'file': name, 'size': bytes.length, 'sha256': sha256.convert(bytes).toString()},
      ],
    }),
  ),
  files: _files(seed),
  boardProfile: _ideaspark,
  settings: null,
  knownVersion: known,
);

/// A board that runs the older version, paired, with nothing owed.
FakeEsp32 _installed() {
  final board = FakeEsp32()
    ..holds(0x9000, Uint8List.fromList(List.filled(64, 0x51)))
    ..holds(_attemptsAt, boardAttempts(payment: false));
  for (final (i, bytes) in _files(0).values.indexed) {
    board.holds(const [0x1000, 0x8000, 0x20000][i], bytes);
  }
  return board;
}

void main() {
  late InMemoryBoardInstallJournal journal;
  late InMemoryBoardBackups backups;
  late FakeEsp32 board;
  late DateTime now;
  DateTime? owedSince;
  late List<BoardInstallStep> steps;

  setUp(() {
    journal = InMemoryBoardInstallJournal();
    backups = InMemoryBoardBackups();
    board = _installed();
    now = backups.now = DateTime.utc(2026, 12, 18, 9);
    owedSince = null;
    steps = [];
  });

  BoardSetup setup() => BoardSetup(
    host: UsbLinkHost(ports: null, connect: null, installationHost: () => 'ref.supabase.co'),
    open: (_) => (serial: board, close: () async {}),
    journal: journal,
    backups: backups,
    waits: () async => ReadyWaits(const {ReadyWait.backupDays: 7}),
    now: () => now,
    backupBytes: 64 * 1024,
  );

  BoardSetupEvents events() => BoardSetupEvents(
    step: steps.add,
    ask: (
      model: (_, _) async => BoardProfile.ideaspark,
      erase: (_) async => fail('nothing is to be erased'),
      payment: (_) async => (since: owedSince),
    ),
  );

  /// The board updated, and the whole of what it held before in the backup (the write reads only a part in tests).
  Future<(BoardInstallRecord, Uint8List)> updated() async {
    final before = Uint8List.fromList(board.flash);
    await setup().run(_port, _job(), events());
    final kept = (await setup().kept()).single.copyWith(boardId: attemptsBoardId);
    journal.unproven[_mac] = kept;
    backups.kept[kept.backup!] = before;
    now = now.add(const Duration(minutes: 5));
    steps.clear();
    board.ops.clear();
    return (kept, before);
  }

  Matcher refused(BoardWriteProblem problem) =>
      throwsA(isA<BoardWriteRefused>().having((e) => e.problem, 'problem', problem));

  /// The refusal came before a byte was written, and the backup stays.
  void untouched(BoardInstallRecord kept, Uint8List held, {int restarts = 1}) {
    expect(board.ops, isNot(contains(EspOp.flashBegin)));
    expect(board.flash, held);
    expect(board.restarts, restarts);
    expect(backups.kept, contains(kept.backup));
    expect(journal.unproven, contains(_mac));
  }

  group('a board on Wi-Fi keeps the backup of what it held', () {
    test('after its restart, with the version it ran and the time', () async {
      final at = now;
      await setup().run(_port, _job(), events());
      expect(journal.open, isEmpty);
      final kept = (await setup().kept()).single;
      expect((kept.mac, kept.version, kept.replaces, kept.backupAt, kept.restartedAt), (_mac, '1.6.0', '1.5.0', at, at));
      expect(backups.kept, contains(kept.backup));
    });

    test('until the server heard it since, with the firmware written', () async {
      final (kept, _) = await updated();
      final later = kept.restartedAt!.add(const Duration(minutes: 2));
      for (final BoardSeen other in [
        (boardId: attemptsBoardId, firmware: '1.5.0', at: later),
        (boardId: attemptsBoardId, firmware: '1.6.0', at: kept.restartedAt!.subtract(const Duration(minutes: 1))),
        (boardId: attemptsBoardId, firmware: '1.6.0', at: null),
        (boardId: 'b2fa6c72-0000-4000-8000-00000000000a', firmware: '1.6.0', at: later),
      ]) {
        expect(await setup().seen([other]), isFalse, reason: '$other');
      }
      expect(backups.kept, hasLength(1));
      expect(await setup().seen([(boardId: attemptsBoardId.toUpperCase(), firmware: '1.6.0', at: later)]), isTrue);
      expect(backups.kept, isEmpty);
      expect(await setup().kept(), isEmpty);
      expect((await journal.installed(_mac))!.version, '1.6.0');
    });

    test('until the person says it works, or forgets the board', () async {
      final (kept, _) = await updated();
      await setup().works(kept);
      expect((backups.kept.length, journal.unproven.length), (0, 0));

      board = _installed();
      await updated();
      await setup().forgetBoard(attemptsBoardId);
      expect((backups.kept.length, journal.unproven.length), (0, 0));
    });

    test('and no longer than this device keeps one', () async {
      await updated();
      now = now.add(const Duration(days: 8));
      expect(await setup().kept(), isEmpty);
    });

    test('a repair of it keeps the way back to what worked, not a copy of what does not', () async {
      final (kept, before) = await updated();
      await setup().run(_port, _job(action: BoardAction.repair, known: '1.6.0'), events());
      expect(steps, isNot(contains(BoardInstallStep.backingUp)));
      final again = (await setup().kept()).single;
      expect((again.backup, again.backupAt, again.replaces), (kept.backup, kept.backupAt, '1.5.0'));
      expect(backups.kept[again.backup], before);
    });

    test('a newer update takes the place of the one before', () async {
      final (kept, _) = await updated();
      await setup().run(_port, _job(version: '1.7.0', known: null, seed: 20), events());
      expect(backups.kept.keys, [isNot(kept.backup)]);
      expect((await setup().kept()).single.replaces, '1.6.0');
    });

    test('a write cut off and begun again goes back to what the board held before the first', () async {
      board
        ..cutAt = EspOp.flashData
        ..cutAfter = 2;
      await expectLater(setup().run(_port, _job(), events()), throwsA(isA<UsbSerialRefused>()));
      final backup = journal.open[_port]!.backup;
      await setup().drop(_port);
      expect(await setup().unfinished(_port), isNull);
      board.plugBackIn();
      steps.clear();
      await setup().run(_port, _job(), events());
      expect(steps, isNot(contains(BoardInstallStep.backingUp)));
      expect((await setup().kept()).single.backup, backup);
    });
  });

  group('Restore', () {
    test('writes back what the board held, reads it back and restarts it', () async {
      final (kept, before) = await updated();
      expect(board.flash, isNot(before));
      await setup().restore(_port, kept, events());
      expect(board.flash, before);
      expect(board.restarts, 2);
      expect(steps.last, BoardInstallStep.done);
      // only what the update had changed was written again
      expect(board.count(EspOp.flashBegin), 2);
      expect(board.count(EspOp.spiFlashMd5), greaterThanOrEqualTo(64));
      expect((backups.kept.length, journal.unproven.length), (0, 0));
      expect((await journal.installed(_mac))!.version, '1.5.0');
    });

    test('after a failed readiness, from the write that never finished', () async {
      final (kept, before) = await updated();
      journal.unproven.clear();
      journal.open[_port] = kept;
      expect((await setup().kept()).single.mac, _mac);
      await setup().restore(_port, kept, events());
      expect(board.flash, before);
      expect(await setup().unfinished(_port), isNull);
    });

    test('without its key, or once its file is gone, touches nothing', () async {
      final (kept, _) = await updated();
      backups.kept.clear();
      await expectLater(setup().restore(_port, kept, events()), throwsA(isA<BoardBackupUnreadable>()));
      expect(board.ops, isEmpty);
      expect(board.restarts, 1);
    });

    test('on another board touches nothing', () async {
      final (kept, _) = await updated();
      board = _installed()..regs[0x3ff5a000 + 4 * 1] = 0x01020304;
      final held = Uint8List.fromList(board.flash);
      await expectLater(setup().restore(_port, kept, events()), refused(BoardWriteProblem.otherBoard));
      untouched(kept, held, restarts: 0);
    });

    test('is refused while the server shows a payment made after the backup; one from before is asked again', () async {
      final (kept, _) = await updated();
      final held = Uint8List.fromList(board.flash);
      owedSince = kept.backupAt!.add(const Duration(minutes: 1));
      await expectLater(setup().restore(_port, kept, events()), refused(BoardWriteProblem.laterSales));
      untouched(kept, held);

      owedSince = kept.backupAt!.subtract(const Duration(minutes: 1));
      await setup().restore(_port, kept, events());
      expect(board.restarts, 2);
    });

    test('is refused for a payment only the board knows, which stays on it', () async {
      final (kept, _) = await updated();
      board.holds(_attemptsAt, boardAttempts(payment: true));
      final held = Uint8List.fromList(board.flash);
      await expectLater(setup().restore(_port, kept, events()), refused(BoardWriteProblem.laterSales));
      untouched(kept, held);
    });

    test('is refused for an offline sale in the journal since the backup, while the server shows nothing', () async {
      final (kept, _) = await updated();
      board.holds(_journalAt + 0x2000, Uint8List.fromList(List.filled(32, 0x42)));
      final held = Uint8List.fromList(board.flash);
      await expectLater(setup().restore(_port, kept, events()), refused(BoardWriteProblem.laterSales));
      untouched(kept, held);
    });

    test('a payment the backup holds too is no reason against it', () async {
      board.holds(_attemptsAt, boardAttempts(payment: true));
      final (kept, before) = await updated();
      await setup().restore(_port, kept, events());
      expect(board.flash, before);
    });

    test('keeps what the board holds now when its own records cannot be read', () async {
      final (kept, before) = await updated();
      board.flash[_attemptsAt + 5] ^= 0xff;
      final held = Uint8List.fromList(board.flash);
      await setup().restore(_port, kept, events());
      expect(board.flash, before);
      expect(backups.kept.values.single, held);
    });

    test('cut off begins again where it was', () async {
      final (kept, before) = await updated();
      board
        ..cutAt = EspOp.flashData
        ..cutAfter = 3;
      await expectLater(setup().restore(_port, kept, events()), throwsA(isA<UsbSerialRefused>()));
      expect(backups.kept, contains(kept.backup));
      board.plugBackIn();
      await setup().restore(_port, kept, events());
      expect(board.flash, before);
      expect(board.restarts, 2);
    });
  });

  test('a board refused an install keeps its package error: nothing is kept for it', () async {
    final job = _job(action: BoardAction.repair, version: '1.5.0', known: '1.4.0');
    await expectLater(setup().run(_port, job, events()), refused(BoardWriteProblem.notSame));
    expect(await setup().kept(), isEmpty);
    expect(job.package, isA<FirmwarePackage>());
  });
}
