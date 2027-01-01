// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5127 -- one action on a board plugged into this computer, from start to the board's first screen: Install, Update and
// Repair write it (board_install.dart) on its port, lent by the host for that time, then wait for the board it started
// (board_readiness.dart); Configure only waits for the board to come up on its new use. A write that stopped resumes
// from the journal: a board already restarted is only waited for again. A board without the USB link (one on Wi-Fi) is
// finished once restarted: its cable carries no hello, and it is followed in Devices once it connects.
// #5257 -- the backup of a board stays until the board has shown that it works: ready on its cable with what was
// written, heard by the server with the firmware written, or the person says so. Until then Restore puts back what it
// held.
import 'dart:async';

import 'package:meta/meta.dart' show visibleForTesting;

import 'board_readiness.dart';
import 'board_ready_waits.dart';
import 'data/usb_link_hello.dart';
import 'device_code.dart' show BoardNetworkSetup, BoardProfile;
import 'esp_rom/board_backup.dart';
import 'esp_rom/board_install.dart';
import 'esp_rom/board_install_journal.dart';
import 'esp_rom/board_restore.dart';
import 'esp_rom/esp_rom_loader.dart' show EspSerial;
import 'usb_link_host.dart';

/// What an action tells as it goes, and the question it may ask.
class BoardSetupEvents extends BoardWriteEvents {
  const BoardSetupEvents({super.step, super.progress, super.chip, required this.ask});

  final BoardWriteQuestions ask;
}

/// #5257 -- a board as the server last heard it.
typedef BoardSeen = ({String boardId, String firmware, DateTime? at});

/// The actions on a port, as the screen uses them.
abstract interface class BoardInstaller {
  /// The write left unfinished on [port]; null when none.
  Future<BoardInstallRecord?> unfinished(String port);

  /// Gives up the unfinished write on [port]: the next one starts from its beginning.
  Future<void> drop(String port);

  /// Installs, updates or repairs the board on [port] with [job], resuming its unfinished write.
  Future<void> run(String port, BoardInstallJob job, BoardSetupEvents events);

  /// #5257 -- the boards written from here that have not shown yet that they work, each with its backup.
  Future<List<BoardInstallRecord>> kept();

  /// #5257 -- the board of [kept] works: its backup is deleted.
  Future<void> works(BoardInstallRecord kept);

  /// #5257 -- what the server knows of the business's boards: one it heard since its restart, with the firmware
  /// written, works. Whether any did.
  Future<bool> seen(Iterable<BoardSeen> boards);

  /// #5257 -- puts back what the board on [port] held before the write of [kept].
  Future<void> restore(String port, BoardInstallRecord kept, BoardSetupEvents events);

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

  /// #5257 -- its backup stays: the board may hold half of it.
  @override
  Future<void> drop(String port) => journal.drop(port);

  @override
  Future<void> forgetBoard(String boardId) async {
    for (final record in [...await journal.unfinishedAll(), ...await journal.kept()]) {
      if (record.boardId != boardId) continue;
      if (record.backup case final backup?) await backups.remove(backup);
      await journal.drop(record.port);
      await journal.settle(record.mac);
    }
  }

  /// The write is over, and no longer resumed. Its backup is deleted once the board works, kept while it is [unproven];
  /// an older one of the same board goes either way.
  Future<void> _finish(BoardInstallRecord record, {bool unproven = false}) async {
    final older = [for (final k in await journal.kept()) if (k.mac == record.mac) k.backup];
    for (final backup in {...older, if (!unproven) record.backup}) {
      if (backup != null && !(unproven && backup == record.backup)) await backups.remove(backup);
    }
    await journal.finish(record, unproven: unproven);
  }

  @override
  Future<List<BoardInstallRecord>> kept() async {
    final at = now(), retention = (await waits()).backupRetention;
    return [
      for (final k in [...await journal.unfinishedAll(), ...await journal.kept()])
        if (k.backup != null && (k.backupAt == null || at.difference(k.backupAt!) <= retention)) k,
    ];
  }

  @override
  Future<void> works(BoardInstallRecord kept) => _finish(kept);

  @override
  Future<bool> seen(Iterable<BoardSeen> boards) async {
    var any = false;
    for (final k in await journal.kept()) {
      final since = k.restartedAt;
      if (since == null || k.boardId == null) continue;
      if (boards.any((b) => b.boardId.toLowerCase() == k.boardId!.toLowerCase() && b.firmware == k.version && (b.at?.isAfter(since) ?? false))) {
        await works(k);
        any = true;
      }
    }
    return any;
  }

  @override
  Future<void> restore(String port, BoardInstallRecord kept, BoardSetupEvents events) async {
    await _lent(port, BoardProfile.values.where((p) => p.key == kept.profile).firstOrNull, (serial) => restoreBoard(
      serial,
      kept,
      site: (port: port, journal: journal, backups: backups, now: now),
      payment: events.ask.payment,
      events: events,
    ));
    // the board holds what the backup held
    if (kept.backup case final backup?) await backups.remove(backup);
    await journal.restored(kept);
    events.step?.call(BoardInstallStep.done);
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
      // #5257 -- its cable says nothing: the server, or the person, says that it works
      await _finish(record, unproven: true);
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
      _lent(port, profile, (serial) => writeBoard(
        serial,
        job,
        site: (port: port, journal: journal, backups: backups, now: now),
        ask: events.ask,
        events: events,
        backupBytes: backupBytes,
      ));

  /// Runs [action] on [port], lent by the host for that time; the board is taken on its link port as it starts.
  Future<T> _lent<T>(String port, BoardProfile? profile, Future<T> Function(EspSerial serial) action) =>
      host.lend(port, () async {
        final opened = open(port);
        try {
          return await action(opened.serial);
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
