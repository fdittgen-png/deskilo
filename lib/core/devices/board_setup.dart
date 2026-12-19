// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5127 -- one action on a board plugged into this computer, from start to the board's first screen: Install, Update and
// Repair write it (board_install.dart) on its port, lent by the host for that time, then wait for the board it started
// (board_readiness.dart); Configure only waits for the board to come up on its new use. A write that stopped resumes
// from the journal: a board already restarted is only waited for again. A board without the USB link (one on Wi-Fi) is
// finished once restarted: its cable carries no hello, and it is followed in Devices once it connects.
import 'dart:async';

import 'package:meta/meta.dart' show visibleForTesting;

import 'board_readiness.dart';
import 'board_ready_waits.dart';
import 'data/usb_link_hello.dart';
import 'device_code.dart' show BoardNetworkSetup, BoardProfile;
import 'esp_rom/board_backup.dart';
import 'esp_rom/board_install.dart';
import 'esp_rom/board_install_journal.dart';
import 'esp_rom/esp_rom_loader.dart' show EspSerial;
import 'usb_link_host.dart';

/// What an action tells as it goes, and the question it may ask.
class BoardSetupEvents extends BoardWriteEvents {
  const BoardSetupEvents({super.step, super.progress, super.chip, required this.confirmModel});

  final BoardModelQuestion confirmModel;
}

/// The actions on a port, as the screen uses them.
abstract interface class BoardInstaller {
  /// The write left unfinished on [port]; null when none.
  Future<BoardInstallRecord?> unfinished(String port);

  /// Gives up the unfinished write on [port]: the next one starts from its beginning.
  Future<void> drop(String port);

  /// Installs, updates or repairs the board on [port] with [job], resuming its unfinished write.
  Future<void> run(String port, BoardInstallJob job, BoardSetupEvents events);

  /// The board [boardId] is forgotten on this device: an unfinished write of it is given up and its backup deleted.
  Future<void> forgetBoard(String boardId);

  /// Waits for the board on [port] to come up as [expect] once its use was changed in the app.
  Future<void> configure(String port, BoardReadyExpectation expect, BoardSetupEvents events);
}

/// A serial port opened for the installer, and its end.
typedef EspSerialOpened = ({EspSerial serial, Future<void> Function() close});

const _steps = {
  ReadyWait.hello: BoardInstallStep.waitingHello,
  ReadyWait.state: BoardInstallStep.waitingState,
  ReadyWait.ready: BoardInstallStep.waitingReady,
};

class BoardSetup implements BoardInstaller {
  BoardSetup({
    required this.host,
    required this.open,
    required this.journal,
    required this.backups,
    required this.waits,
    required this.now,
    this.unit = ReadyWaits.second,
    @visibleForTesting this.backupBytes,
  });

  final UsbLinkHost host;
  final EspSerialOpened Function(String path) open;
  final BoardInstallJournal journal;
  final BoardBackupStore backups;
  final Future<ReadyWaits> Function() waits;
  final DateTime Function() now;

  /// One second of the waits (shorter in tests).
  final Duration unit;

  /// How much of the flash is backed up, in tests; the whole flash otherwise.
  final int? backupBytes;

  @override
  Future<BoardInstallRecord?> unfinished(String port) => journal.unfinished(port);

  /// The backup of [port]'s unfinished write is deleted with it.
  @override
  Future<void> drop(String port) async {
    if ((await journal.unfinished(port))?.backup case final backup?) await backups.remove(backup);
    await journal.drop(port);
  }

  @override
  Future<void> forgetBoard(String boardId) async {
    for (final record in await journal.unfinishedAll()) {
      if (record.boardId == boardId) await drop(record.port);
    }
  }

  /// The board is ready: its write is no longer resumed, and its backup is deleted.
  Future<void> _finish(BoardInstallRecord record) async {
    if (record.backup case final backup?) await backups.remove(backup);
    await journal.finish(record);
  }

  @override
  Future<void> run(String port, BoardInstallJob job, BoardSetupEvents events) async {
    final profile = BoardProfile.values.firstWhere((p) => p.key == job.boardProfile);
    // backups left behind by installs never finished are kept no longer than this device says
    await backups.expire((await waits()).backupRetention, now());
    final before = host.boards[port]?.hello;
    final left = await journal.unfinished(port);
    final waitOnly = left != null &&
        left.restarted &&
        left.action == job.action &&
        left.profile == job.boardProfile &&
        left.version == job.package.version;
    var record = waitOnly ? left : await _write(port, job, events, profile);
    // the board said who it is before the write: its identity is kept, so the same id is waited for
    if (record.boardId == null && before != null) {
      record = record.copyWith(boardId: before.id);
      await journal.keep(record);
    }
    if (profile.networkSetup != BoardNetworkSetup.usbHost) {
      await _finish(record);
      events.step?.call(BoardInstallStep.done);
      return;
    }
    final written = record;
    final hello = await _ready(
      (boardId: record.boardId, role: job.action.keepsSettings ? null : job.settings?.role.name, revision: record.revision),
      events,
      // the board taken after the write named itself: a wait resumed later waits for that board
      named: (id) => unawaited(journal.keep(written.copyWith(boardId: id))),
    );
    await _finish(record.copyWith(boardId: hello.id));
    events.step?.call(BoardInstallStep.done);
  }

  /// Writes [job] on [port], lent by the host meanwhile; the board written is taken on its link port as it starts.
  Future<BoardInstallRecord> _write(String port, BoardInstallJob job, BoardSetupEvents events, BoardProfile profile) =>
      host.lend(port, () async {
        final opened = open(port);
        try {
          return await writeBoard(
            opened.serial,
            job,
            site: (port: port, journal: journal, backups: backups, now: now),
            confirmModel: events.confirmModel,
            events: events,
            backupBytes: backupBytes,
          );
        } finally {
          await opened.close();
        }
      }, adopt: profile);

  @override
  Future<void> configure(String port, BoardReadyExpectation expect, BoardSetupEvents events) async {
    await _ready(expect, events);
    events.step?.call(BoardInstallStep.done);
  }

  Future<UsbLinkBoardHello> _ready(
    BoardReadyExpectation expect,
    BoardSetupEvents events, {
    void Function(String id)? named,
  }) async => awaitBoardReady(
    host,
    expect,
    waits: await waits(),
    unit: unit,
    named: named,
    step: (w) => events.step?.call(_steps[w]!),
  );
}
