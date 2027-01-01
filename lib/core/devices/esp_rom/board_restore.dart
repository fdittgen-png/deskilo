// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5257 -- what a board held before its last write, put back from the backup taken then: its firmware, its settings and
// its identity. The backup is read first (without its key nothing is touched), the board must be the one it was taken
// from, and a payment or sales the board took since stop it before a byte is written, whether the board still holds
// them or the server shows them. When the board's own records cannot be read, what it holds now is kept as a backup of
// its own first. Only what differs is written, each part read back, so a restore cut off is begun again where it was;
// the board restarts once all of it compared.
import 'dart:typed_data';

import '../board_flash.dart';
import '../device_code.dart' show BoardProfile;
import 'board_backup.dart';
import 'board_held.dart';
import 'board_install.dart';
import 'board_install_journal.dart';
import 'esp_chip_info.dart';
import 'esp_rom_loader.dart';

/// The part of the flash compared and written at once.
const _part = 64 * 1024;

/// Writes the backup of [kept] back on the board at the end of [serial]. Throws [BoardBackupUnreadable], a
/// [BoardWriteRefused] or what the loader says, before it has restarted the board.
Future<void> restoreBoard(
  EspSerial serial,
  BoardInstallRecord kept, {
  required BoardWriteSite site,
  required BoardPaymentLookup payment,
  BoardWriteEvents events = const BoardWriteEvents(),
}) async {
  final profile = BoardProfile.values.where((p) => p.key == kept.profile).firstOrNull;
  final backup = kept.backup;
  if (profile == null || backup == null) throw const BoardBackupUnreadable();
  final before = await site.backups.read(backup);
  final size = boardFlashOf(profile).size;
  if (before.length != size) throw const BoardBackupUnreadable();
  final loader = EspRomLoader(serial);
  void step(BoardInstallStep s) => events.step?.call(s);
  try {
    step(BoardInstallStep.connecting);
    await loader.connect();
    step(BoardInstallStep.checking);
    final chip = await loader.chipInfo();
    events.chip?.call(chip);
    if (chip.mac != kept.mac) throw BoardWriteRefused(BoardWriteProblem.otherBoard, chip.mac);
    await loader.changeBaudRate(boardWriteBaud);
    final since = await loader.since(before);
    if (since == BoardSince.sales || await _owedLater(kept, payment)) {
      throw const BoardWriteRefused(BoardWriteProblem.laterSales);
    }
    if (since == BoardSince.unknown) {
      step(BoardInstallStep.backingUp);
      final now = await loader.readFlash(0, size, progress: (n) => events.progress?.call(n, size));
      await site.backups.keep(boardBackupName(profile, chip, site.now()), now);
    }
    step(BoardInstallStep.writing);
    for (var at = 0; at < size; at += _part) {
      final part = (offset: at, bytes: Uint8List.sublistView(before, at, at + _part));
      if (!await loader.holds(part)) {
        await loader.writeImage(part);
        await loader.verifyImage(part);
      }
      events.progress?.call(at + _part, size);
    }
    step(BoardInstallStep.restarting);
    await loader.hardReset();
  } finally {
    await loader.close();
  }
}

/// Whether the server shows a payment the board took after the backup and has not settled. One it kept already then is
/// asked again by the board itself, under the same request.
Future<bool> _owedLater(BoardInstallRecord kept, BoardPaymentLookup payment) async {
  final id = kept.boardId, at = kept.backupAt;
  final since = id == null ? null : (await payment(id))?.since;
  return since != null && (at == null || since.isAfter(at));
}
