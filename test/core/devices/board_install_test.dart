// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466, #5127 -- a board written from the app, against the fake ROM loader. The invariants: the whole flash is backed
// up before the first byte is written; each image is written, read back and compared before the next; the board is
// restarted only once everything compared; the chip's revision and MAC address are read; when models share a chip the
// person names this board's before any write; an update or a repair keeps the identity, the settings and the unsettled
// sales; an install interrupted at any step resumes from its last verified one (made-up values only).
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:deskilo/core/devices/board_flash.dart';
import 'package:deskilo/core/devices/data/firmware_package_json.dart';
import 'package:deskilo/core/devices/device_code.dart';
import 'package:deskilo/core/devices/esp_rom/board_install.dart';
import 'package:deskilo/core/devices/esp_rom/board_install_journal.dart';
import 'package:deskilo/core/devices/esp_rom/board_settings.dart';
import 'package:deskilo/core/devices/esp_rom/esp_chip_info.dart';
import 'package:deskilo/core/devices/esp_rom/esp_rom_loader.dart';
import 'package:deskilo/core/devices/esp_rom/firmware_package.dart';
import 'package:deskilo/core/devices/usb_serial_refusal.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/board_install_doubles.dart';
import 'fake_esp32.dart';

Uint8List _bytes(int n, int seed) => Uint8List.fromList(List.generate(n, (i) => (i * 17 + seed) & 0xff));

const _port = '/dev/cu.usbserial-0001';
const _ideaspark = 'ideaspark_st7789_v1';
const _offsets = {'bootloader.bin': 0x1000, 'partition-table.bin': 0x8000, 'deskilo_till.bin': 0x20000};

/// The package's files, each image made from [seed] so another version holds other bytes.
Map<String, Uint8List> _files([int seed = 0]) => {
  'bootloader.bin': _bytes(5000, 1 + seed),
  'partition-table.bin': _bytes(3072, 2 + seed),
  'deskilo_till.bin': _bytes(40000, 3 + seed),
};

FirmwarePackage _package({String profile = _ideaspark, String chip = 'esp32', String version = '1.5.0', int tableAt = 0x8000, int seed = 0}) =>
    readFirmwarePackage(
      jsonEncode({
        'format': 1,
        'profile': profile,
        'chip': chip,
        'version': version,
        'images': [
          for (final MapEntry(key: f, value: b) in _files(seed).entries)
            {
              'offset': f == 'partition-table.bin' ? tableAt : _offsets[f],
              'file': f,
              'size': b.length,
              'sha256': sha256.convert(b).toString(),
            },
        ],
      }),
    );

const _settings = BoardSettings(
  role: BoardRole.tag,
  language: 'de',
  networks: [(name: 'Studio', password: 'not-a-real-pass')],
  server: 'https://example.invalid',
  publicKey: 'public-test-key',
  revision: 42,
);

BoardInstallJob _job({
  BoardAction action = BoardAction.install,
  FirmwarePackage? package,
  String profile = _ideaspark,
  BoardSettings? settings = _settings,
  String? knownVersion,
  int seed = 0,
}) => (
  action: action,
  package: package ?? _package(seed: seed),
  files: _files(seed),
  boardProfile: profile,
  settings: settings,
  knownVersion: knownVersion,
);

/// The backup is bounded in the tests: the fake ROM answers 64 bytes at a time, as the real one.
const _backupBytes = 64 * 1024;

void main() {
  late InMemoryBoardInstallJournal journal;
  late InMemoryBoardBackups backups;
  late List<(List<BoardProfile>, EspChipInfo)> asked;
  BoardProfile? answer = BoardProfile.ideaspark;

  setUp(() {
    journal = InMemoryBoardInstallJournal();
    backups = InMemoryBoardBackups();
    asked = [];
    answer = BoardProfile.ideaspark;
  });

  Future<BoardInstallRecord> write(FakeEsp32 board, BoardInstallJob job, {List<BoardInstallStep>? steps, List<EspChipInfo>? chips}) =>
      writeBoard(
        board,
        job,
        site: (port: _port, journal: journal, backups: backups, now: () => DateTime(2026, 12, 18, 9, 30, 5)),
        confirmModel: (models, chip) async {
          asked.add((models, chip));
          return answer;
        },
        events: BoardWriteEvents(step: steps?.add, chip: chips?.add),
        backupBytes: _backupBytes,
      );

  test('the flash is backed up, each image written and read back, and only then the board restarts', () async {
    final board = FakeEsp32();
    final before = Uint8List.fromList(board.flash.sublist(0, _backupBytes));
    final steps = <BoardInstallStep>[];
    final chips = <EspChipInfo>[];
    final record = await write(board, _job(), steps: steps, chips: chips);

    for (final MapEntry(key: f, value: b) in _files().entries) {
      expect(board.flash.sublist(_offsets[f]!, _offsets[f]! + b.length), b, reason: f);
    }
    expect(board.flash.sublist(boardSettingsOffset, boardSettingsOffset + boardSettingsSize), _settings.image().bytes);
    expect(board.restarts, 1);
    expect(board.baud, 460800);
    // the backup is what the board held before the write, kept under the model, the board's MAC and the time
    const name = '$_ideaspark-240ac4123456-20261218-093005.bin';
    expect(backups.kept[name], before);
    expect(record.backup, name);
    expect(steps, [
      BoardInstallStep.connecting,
      BoardInstallStep.checking,
      BoardInstallStep.backingUp,
      for (var i = 0; i < 4; i++) ...[BoardInstallStep.writing, BoardInstallStep.verifying],
      BoardInstallStep.restarting,
    ]);
    // the backup is read before the first write
    expect(board.ops.indexOf(EspOp.readFlashSlow), lessThan(board.ops.indexOf(EspOp.flashBegin)));
    expect(chips.single, (chip: EspChip.esp32, major: 3, minor: 0, mac: '24:0a:c4:12:34:56'));
    expect(record.restarted, isTrue);
    expect(record.verified, {0x1000, 0x8000, 0x9000, 0x20000});
    expect(record.revision, 42);
    expect(journal.open[_port], record);
  });

  test('the chip and its revision of an ESP32-P4, which no other model shares, so nobody is asked', () async {
    final board = FakeEsp32(p4: true);
    final chips = <EspChipInfo>[];
    await write(
      board,
      _job(package: _package(profile: 'elecrow_p4_101_v1', chip: 'esp32p4'), profile: 'elecrow_p4_101_v1', settings: null),
      chips: chips,
    );
    expect(chips.single, (chip: EspChip.esp32p4, major: 1, minor: 2, mac: 'c0:de:78:90:ab:cd'));
    expect(asked, isEmpty);
    expect(board.restarts, 1);
  });

  group('a chip several models share', () {
    test('the person is asked which model before anything is read back or written', () async {
      final board = FakeEsp32();
      await write(board, _job());
      expect(asked.single.$1, [BoardProfile.e32r40t, BoardProfile.ideaspark, BoardProfile.e32r28t]);
      expect(asked.single.$2.chip, EspChip.esp32);
    });

    test('no answer writes nothing and does not restart the board', () async {
      answer = null;
      final board = FakeEsp32();
      await expectLater(
        write(board, _job()),
        throwsA(isA<BoardWriteRefused>().having((e) => e.problem, 'problem', BoardWriteProblem.modelNotConfirmed)),
      );
      expect(board.ops, isNot(contains(EspOp.readFlashSlow)));
      expect(board.ops, isNot(contains(EspOp.flashBegin)));
      expect(board.restarts, 0);
      expect(journal.open, isEmpty);
    });

    test('a model the package is not for is refused before a write', () async {
      answer = BoardProfile.e32r40t;
      final board = FakeEsp32();
      await expectLater(
        write(board, _job()),
        throwsA(isA<FirmwarePackageRefused>().having((e) => e.problem, 'problem', FirmwarePackageProblem.otherBoard)),
      );
      expect(board.ops, isNot(contains(EspOp.flashBegin)));
    });
  });

  test('a package for another chip writes nothing', () async {
    final other = FakeEsp32(p4: true);
    await expectLater(
      write(other, _job()),
      throwsA(isA<FirmwarePackageRefused>().having((e) => e.problem, 'problem', FirmwarePackageProblem.otherChip)),
    );
    expect(other.ops, isNot(contains(EspOp.flashBegin)));
  });

  test('settings that would overwrite an image of the package are refused before a write', () async {
    final board = FakeEsp32();
    await expectLater(write(board, _job(package: _package(tableAt: 0x9000))), throwsA(isA<BoardInstallOverlap>()));
    expect(board.ops, isNot(contains(EspOp.flashBegin)));
  });

  test('a write that does not read back is said, the board is not restarted, and nothing after it is written', () async {
    final board = FakeEsp32()..corrupt = true;
    await expectLater(write(board, _job()), throwsA(isA<EspVerifyFailed>().having((e) => e.offset, 'offset', 0x1000)));
    expect(board.restarts, 0);
    expect(board.count(EspOp.flashBegin), 1);
    final kept = journal.open[_port]!;
    expect(kept.verified, isEmpty);
    expect(kept.restarted, isFalse);
    // the backup was kept before it, for the person
    expect(backups.kept, hasLength(1));
  });

  test('a backup that cannot be kept stops the write before it begins', () async {
    backups.full = true;
    final board = FakeEsp32();
    await expectLater(
      write(board, _job()),
      throwsA(isA<BoardWriteRefused>().having((e) => e.problem, 'problem', BoardWriteProblem.backupFailed)),
    );
    expect(board.ops, isNot(contains(EspOp.flashBegin)));
    expect(board.restarts, 0);
  });

  group('an update and a repair', () {
    FakeEsp32 installed() {
      final board = FakeEsp32();
      final flash = boardFlashOf(BoardProfile.ideaspark);
      // the board's settings, identity and unsettled payment, and its journal
      board.flash.fillRange(boardSettingsOffset, boardSettingsOffset + 64, 0x51);
      board.flash.fillRange(flash.attempts.offset, flash.attempts.offset + 64, 0x52);
      board.flash.fillRange(flash.journal.offset, flash.journal.offset + 64, 0x53);
      return board;
    }

    void kept(FakeEsp32 board) {
      final flash = boardFlashOf(BoardProfile.ideaspark);
      expect(board.flash.sublist(boardSettingsOffset, boardSettingsOffset + 64), List.filled(64, 0x51));
      expect(board.flash.sublist(flash.attempts.offset, flash.attempts.offset + 64), List.filled(64, 0x52));
      expect(board.flash.sublist(flash.journal.offset, flash.journal.offset + 64), List.filled(64, 0x53));
    }

    test('an update writes the newer package and keeps the settings, the identity and the unsettled sales', () async {
      final board = installed();
      final record = await write(
        board,
        _job(action: BoardAction.update, package: _package(version: '1.6.0', seed: 9), seed: 9, knownVersion: '1.5.2'),
      );
      expect(board.flash.sublist(0x20000, 0x20000 + 40000), _files(9)['deskilo_till.bin']);
      kept(board);
      expect(board.restarts, 1);
      // no settings were written: nothing to say back once ready
      expect(record.revision, isNull);
      expect(record.verified, {0x1000, 0x8000, 0x20000});
    });

    test('an update needs a newer package, and the version the board runs', () async {
      for (final (known, problem) in [
        ('1.5.0', BoardWriteProblem.notNewer),
        ('1.10.0', BoardWriteProblem.notNewer),
        (null, BoardWriteProblem.versionUnknown),
      ]) {
        final board = installed();
        await expectLater(
          write(board, _job(action: BoardAction.update, knownVersion: known)),
          throwsA(isA<BoardWriteRefused>().having((e) => e.problem, 'problem', problem)),
          reason: '$known',
        );
        expect(board.ops, isNot(contains(EspOp.flashBegin)));
      }
    });

    test('the version a board finished here runs is known by its MAC address', () async {
      await journal.finish(
        const BoardInstallRecord(port: '/dev/other', action: BoardAction.install, profile: _ideaspark, version: '1.4.0', mac: '24:0a:c4:12:34:56'),
      );
      final board = installed();
      await write(board, _job(action: BoardAction.update));
      expect(board.restarts, 1);
      kept(board);
    });

    test('a repair writes the same package again, and refuses another version', () async {
      final board = installed();
      await write(board, _job(action: BoardAction.repair, knownVersion: '1.5.0'));
      expect(board.restarts, 1);
      kept(board);
      final other = installed();
      await expectLater(
        write(other, _job(action: BoardAction.repair, knownVersion: '1.4.0')),
        throwsA(isA<BoardWriteRefused>().having((e) => e.problem, 'problem', BoardWriteProblem.notSame)),
      );
    });

    test('a package whose image falls on the unsettled sales is refused', () async {
      final board = installed();
      final journalAt = boardFlashOf(BoardProfile.ideaspark).journal.offset;
      await expectLater(
        write(board, _job(action: BoardAction.repair, package: _package(tableAt: journalAt))),
        throwsA(isA<BoardInstallOverlap>()),
      );
      kept(board);
    });
  });

  group('an install interrupted resumes from its last verified step', () {
    Future<void> interrupted(FakeEsp32 board) =>
        expectLater(write(board, _job()), throwsA(isA<UsbSerialRefused>()));

    test('during the backup: the backup is taken again, then the install runs whole', () async {
      final board = FakeEsp32()
        ..cutAt = EspOp.readFlashSlow
        ..cutAfter = 100;
      await interrupted(board);
      expect(journal.open, isEmpty);
      expect(board.ops, isNot(contains(EspOp.flashBegin)));
      board.plugBackIn();
      final record = await write(board, _job());
      expect(record.restarted, isTrue);
      expect(backups.kept, hasLength(1));
    });

    test('during the first image: the backup is not taken again', () async {
      final board = FakeEsp32()
        ..cutAt = EspOp.flashData
        ..cutAfter = 2;
      await interrupted(board);
      expect(journal.open[_port]!.backup, isNotNull);
      final reads = board.count(EspOp.readFlashSlow);
      board.plugBackIn();
      await write(board, _job());
      expect(board.count(EspOp.readFlashSlow), reads);
      expect(board.restarts, 1);
    });

    test('while an image is read back: the images read back before are not written again', () async {
      final board = FakeEsp32()
        ..cutAt = EspOp.spiFlashMd5
        ..cutAfter = 2;
      await interrupted(board);
      expect(journal.open[_port]!.verified, {0x1000, 0x8000});
      final begun = board.count(EspOp.flashBegin);
      board.plugBackIn();
      await write(board, _job());
      // only the settings and the firmware were written in the second try
      expect(board.count(EspOp.flashBegin) - begun, 2);
      expect(board.restarts, 1);
      for (final MapEntry(key: f, value: b) in _files().entries) {
        expect(board.flash.sublist(_offsets[f]!, _offsets[f]! + b.length), b, reason: f);
      }
    });

    test('an image changed on the board since it was read back is written again', () async {
      final board = FakeEsp32()
        ..cutAt = EspOp.spiFlashMd5
        ..cutAfter = 2;
      await interrupted(board);
      board
        ..plugBackIn()
        ..flash[0x1000] ^= 0xff;
      final begun = board.count(EspOp.flashBegin);
      await write(board, _job());
      expect(board.count(EspOp.flashBegin) - begun, 3);
    });

    test('after the restart: nothing is written again', () async {
      final board = FakeEsp32();
      await write(board, _job());
      final begun = board.count(EspOp.flashBegin);
      final record = await write(board, _job());
      expect(board.count(EspOp.flashBegin), begun);
      expect(record.restarted, isTrue);
    });

    test('another board on the same port starts from its beginning', () async {
      final board = FakeEsp32()
        ..cutAt = EspOp.spiFlashMd5
        ..cutAfter = 2;
      await interrupted(board);
      final other = FakeEsp32()..regs[0x3ff5a000 + 4 * 1] = 0x01020304;
      await write(other, _job());
      expect(other.count(EspOp.readFlashSlow), greaterThan(0));
      expect(other.count(EspOp.flashBegin), 4);
      expect(journal.open[_port]!.mac, '24:0a:01:02:03:04');
    });
  });

  test('versions are ordered by their numbers', () {
    expect(compareFirmwareVersions('1.10.0', '1.9.2'), greaterThan(0));
    expect(compareFirmwareVersions('1.5.0', '1.5.0-dirty'), 0);
    expect(compareFirmwareVersions('1.4.9', '1.5'), lessThan(0));
  });
}
