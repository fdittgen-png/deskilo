// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- a board installed from the app in one go: the board put in its download mode and its chip read, the package
// checked against that chip and the board model the person named, the firmware and the settings written, each read back
// by the board's own MD5, and only then the board restarted. Whatever stops it is said with its step; a board whose write
// did not read back is never restarted on it.
// #5127 -- the same for an update (a newer package of the same model) and a repair (the same package again), which keep
// the board's identity, settings and unsettled sales. The chip's revision and MAC address are read and shown; when
// several models share the chip, the person says which one this board is before anything is written. The whole flash is
// read back into a file on this device first. Each image is written, read back and compared before the next, and the
// journal keeps each step, so an interrupted write resumes after its last verified one on the same board.
// #5257 -- the package must be built for the flash the chip says it has, and an update or a repair for the layout the
// board has: its images go where the board's own table puts them. An install may lay a board out anew, which loses what
// it holds of its own: a payment or sales not settled refuse it, an identity (or a board that cannot be read) is asked
// about first, a board never written is not.
import 'dart:typed_data';

import 'package:meta/meta.dart' show visibleForTesting;

import '../../failure/app_failure.dart' show TypedRefusal;
import '../../trace/trace_logger.dart';
import '../board_flash.dart';
import '../device_code.dart' show BoardProfile;
import 'board_backup.dart';
import 'board_held.dart';
import 'board_install_journal.dart';
import 'board_settings.dart';
import 'esp_chip_info.dart';
import 'esp_rom_loader.dart';
import 'firmware_package.dart';
import 'partition_table.dart';

/// Where an install is: on the board's loader, then (board_readiness.dart) waiting for the board it started.
enum BoardInstallStep {
  connecting,
  checking,
  backingUp,
  writing,
  verifying,
  restarting,
  waitingHello,
  waitingState,
  waitingReady,
  done,
}

/// An image would overwrite a part of the flash this write keeps (or another image).
class BoardInstallOverlap implements TypedRefusal {
  const BoardInstallOverlap(this.offset);

  final int offset;

  @override
  String toString() => 'BoardInstallOverlap: the image at 0x${offset.toRadixString(16)} overlaps what is kept';
}

/// Why a write does not begin.
enum BoardWriteProblem {
  /// The person did not say which model the board is.
  modelNotConfirmed,

  /// An update needs the version the board runs, and it is not known.
  versionUnknown,

  /// An update's package is not newer than what the board runs.
  notNewer,

  /// A repair's package is not the version the board runs.
  notSame,

  /// The backup could not be kept on this device.
  backupFailed,

  /// #5257 -- the board's flash is not the size the package was built for (or does not say its size).
  flashSize,

  /// #5257 -- the package was built for another way to read the flash than this model's.
  flashMode,

  /// #5257 -- the board's flash is laid out otherwise than the package's: only an install can write it.
  layoutChanged,

  /// #5257 -- an install would lose a payment or sales the board has not settled.
  salesKept,

  /// #5257 -- an install would lose what the board holds, and the person did not say yes.
  eraseNotConfirmed,

  /// #5257 -- the backup was taken from another board.
  otherBoard,

  /// #5257 -- the board took a payment or sales after the backup, which a restore would lose.
  laterSales,
}

class BoardWriteRefused implements TypedRefusal {
  const BoardWriteRefused(this.problem, [this.detail = '']);

  final BoardWriteProblem problem;
  final String detail;

  @override
  String toString() => 'BoardWriteRefused: ${problem.name} $detail';
}

/// What one write puts on a board: [package] (its [files] by name) for a board of [boardProfile], with [settings] for an
/// install (an update and a repair keep the board's). [knownVersion] is the version the board said it runs, when it
/// said one.
typedef BoardInstallJob = ({
  BoardAction action,
  FirmwarePackage package,
  Map<String, Uint8List> files,
  String boardProfile,
  BoardSettings? settings,
  String? knownVersion,
});

/// Asks the person which of [models] the board with [chip] is; null when they do not say.
typedef BoardModelQuestion = Future<BoardProfile?> Function(List<BoardProfile> models, EspChipInfo chip);

/// #5257 -- asks the person whether an install may lose what the board holds ([held]: its identity, or what cannot be
/// read); true only for a yes.
typedef BoardEraseQuestion = Future<bool> Function(BoardHeld held);

/// #5257 -- since when the server shows a payment the board [boardId] has not settled ([since] null: none); null when
/// the board is not known here.
typedef BoardPaymentLookup = Future<({DateTime? since})?> Function(String boardId);

/// #5257 -- what a write asks as it goes: the person, and the server.
typedef BoardWriteQuestions = ({BoardModelQuestion model, BoardEraseQuestion erase, BoardPaymentLookup payment});

/// Nobody to ask and nothing known, for an action that writes nothing: every answer stops a write.
final BoardWriteQuestions noBoardQuestions = (
  model: (_, _) async => null,
  erase: (_) async => false,
  payment: (_) async => null,
);

/// What a write tells as it goes.
class BoardWriteEvents {
  const BoardWriteEvents({this.step, this.progress, this.chip});

  final void Function(BoardInstallStep step)? step;

  /// The bytes done of the step running (read back, or written).
  final void Function(int done, int total)? progress;
  final void Function(EspChipInfo chip)? chip;
}

/// The speed the board is written at, once its ROM answers at its own.
const boardWriteBaud = 460800;

/// Where a write is kept on this device: the [port] it runs on, its [journal], its [backups] and the clock ([now]).
typedef BoardWriteSite = ({
  String port,
  BoardInstallJournal journal,
  BoardBackupStore backups,
  DateTime Function() now,
});

/// Writes [job] on the board at the end of [serial] on the port of [site], resuming the journal's unfinished write of the same job on
/// the same board. Returns the record of the write once the board is restarted on it. [backupBytes] bounds the backup in
/// tests (the ROM reads 64 bytes an answer); the whole flash otherwise.
Future<BoardInstallRecord> writeBoard(
  EspSerial serial,
  BoardInstallJob job, {
  required BoardWriteSite site,
  required BoardWriteQuestions ask,
  BoardWriteEvents events = const BoardWriteEvents(),
  int? backupBytes,
}) async {
  final (:port, :journal, :backups, :now) = site;
  final loader = EspRomLoader(serial);
  void step(BoardInstallStep s) => events.step?.call(s);
  try {
    step(BoardInstallStep.connecting);
    await loader.connect();
    step(BoardInstallStep.checking);
    final chip = await loader.chipInfo();
    events.chip?.call(chip);
    await _confirmModel(job, chip, ask.model);
    final settings = job.action.keepsSettings ? null : job.settings;
    final images = [
      ...job.package.imagesFor(boardProfile: job.boardProfile, boardChip: loader.chip, files: job.files),
      ?settings?.image(),
    ];
    final profile = BoardProfile.values.firstWhere((p) => p.key == job.boardProfile);
    final flash = boardFlashOf(profile);
    final table = job.package.tableIn(job.files);
    await _flashHolds(loader, job.package, flash, table);
    _noOverlap(images, flash.kept(keepSettings: job.action.keepsSettings));
    final installed = await journal.installed(chip.mac);
    _versionHolds(job, job.knownVersion ?? installed?.version);

    var record = await journal.unfinished(port);
    if (record == null ||
        !record.sameWrite(action: job.action, profile: job.boardProfile, version: job.package.version, mac: chip.mac)) {
      record = BoardInstallRecord(
        port: port,
        action: job.action,
        profile: job.boardProfile,
        version: job.package.version,
        mac: chip.mac,
        boardId: installed?.boardId,
        replaces: job.knownVersion ?? installed?.version,
        revision: job.action.keepsSettings ? null : job.settings?.revision,
      );
    }
    await _layoutHolds(loader, job, table, ask, (
      read: switch (record.backup) {
        final kept? when await backups.has(kept) => await backups.read(kept),
        _ => null,
      },
      boardId: record.boardId,
    ));
    await loader.changeBaudRate(boardWriteBaud);

    if (record.backup == null) record = await _heldBefore(record, site);
    if (record.backup == null || !await backups.has(record.backup!)) {
      step(BoardInstallStep.backingUp);
      final size = backupBytes ?? flash.size;
      final held = await loader.readFlash(0, size, progress: (n) => events.progress?.call(n, size));
      try {
        final at = now();
        record = record.copyWith(
          backup: await backups.keep(boardBackupName(profile, chip, at), held),
          backupAt: at,
          boardId: boardIdIn(held),
        );
      } on Object catch (e, st) {
        TraceLogger.instance.warn('devices', 'a board backup could not be kept', error: e, stackTrace: st);
        throw BoardWriteRefused(BoardWriteProblem.backupFailed, '$e');
      }
      await journal.keep(record);
    }

    for (final image in images) {
      // an image read back in an earlier try is written again only when the board no longer holds it
      if (record!.verified.contains(image.offset) && await loader.holds(image)) continue;
      step(BoardInstallStep.writing);
      await loader.writeImage(image, progress: (n) => events.progress?.call(n, image.bytes.length));
      step(BoardInstallStep.verifying);
      await loader.verifyImage(image);
      record = record.copyWith(verified: {...record.verified, image.offset});
      await journal.keep(record);
    }

    step(BoardInstallStep.restarting);
    await loader.hardReset();
    record = record!.copyWith(restarted: true, restartedAt: now());
    await journal.keep(record);
    return record;
  } finally {
    await loader.close();
  }
}

/// When the chip is shared by several models, the person names this board's before a write: the package must be for it.
Future<void> _confirmModel(BoardInstallJob job, EspChipInfo chip, BoardModelQuestion confirmModel) async {
  final models = boardsOfChip(chip.chip);
  if (models.length < 2) return;
  final named = await confirmModel(models, chip);
  if (named == null) throw const BoardWriteRefused(BoardWriteProblem.modelNotConfirmed);
  if (named.key != job.boardProfile) throw FirmwarePackageRefused(FirmwarePackageProblem.otherBoard, named.key);
}

/// #5257 -- the package is built for this board's flash: its size as the chip says it, its mode as the model has it, and
/// a table that leaves the board's own parts where this app keeps its hands off.
Future<void> _flashHolds(EspRomLoader loader, FirmwarePackage package, BoardFlash flash, PartitionTable table) async {
  final size = await loader.flashSize();
  if (size != package.flashSize || size != flash.size) {
    throw BoardWriteRefused(BoardWriteProblem.flashSize, '${size ?? 'unknown'}, built for ${package.flashSize}');
  }
  if (package.flashMode != flash.mode) throw BoardWriteRefused(BoardWriteProblem.flashMode, package.flashMode);
  for (final (name, region) in [('nvs', flash.settings), ('attempts', flash.attempts), ('journal', flash.journal)]) {
    final part = table.named(name);
    if (part == null || part.offset != region.offset || part.size != region.size) {
      throw FirmwarePackageRefused(FirmwarePackageProblem.badPartitionTable, name);
    }
  }
}

/// #5257 -- the board is laid out as the package: an update or a repair goes no further otherwise, and an install only
/// once nothing unsettled is lost and the person agreed to lose the rest. [before] is what an earlier try of this write
/// read back, when it got that far: a table it was cut off on is taken from there.
Future<void> _layoutHolds(
  EspRomLoader loader,
  BoardInstallJob job,
  PartitionTable table,
  BoardWriteQuestions ask,
  ({Uint8List? read, String? boardId}) before,
) async {
  var board = await loader.boardTable();
  if (board.layout != BoardLayout.known) {
    if (before.read case final read? when read.length >= partitionTableOffset + partitionTableSize) {
      board = boardTableIn(Uint8List.sublistView(read, partitionTableOffset, partitionTableOffset + partitionTableSize));
    }
  }
  if (board.table?.same(table) ?? false) return;
  if (job.action.keepsSettings) throw BoardWriteRefused(BoardWriteProblem.layoutChanged, board.layout.name);
  final held = await loader.held(board);
  final id = held.boardId ?? before.boardId;
  final owed = id != null && (await ask.payment(id))?.since != null;
  if (held.payment || held.sales || owed) throw const BoardWriteRefused(BoardWriteProblem.salesKept);
  if ((held.identity || held.unknown) && !await ask.erase(held)) {
    throw const BoardWriteRefused(BoardWriteProblem.eraseNotConfirmed);
  }
}

/// #5257 -- [record] with the backup an earlier write of the same board left, when that is the way back to what worked:
/// one that never restarted the board (it may hold half of it), or any when the same firmware is only written again.
Future<BoardInstallRecord> _heldBefore(BoardInstallRecord record, BoardWriteSite site) async {
  final earlier = [?await site.journal.unfinished(record.port), ...await site.journal.kept()];
  for (final e in earlier) {
    if (e.mac != record.mac || e.backup == null) continue;
    if (e.restarted && record.action != BoardAction.repair) continue;
    if (await site.backups.has(e.backup!)) {
      return record.copyWith(backup: e.backup, backupAt: e.backupAt, boardId: e.boardId, replaces: e.replaces);
    }
  }
  return record;
}

/// An update needs a newer package than the board's; a repair the same one, when the board's is known.
void _versionHolds(BoardInstallJob job, String? known) {
  final version = job.package.version;
  switch (job.action) {
    case BoardAction.update when known == null:
      throw const BoardWriteRefused(BoardWriteProblem.versionUnknown);
    case BoardAction.update when compareFirmwareVersions(version, known!) <= 0:
      throw BoardWriteRefused(BoardWriteProblem.notNewer, known);
    case BoardAction.repair when known != null && compareFirmwareVersions(version, known) != 0:
      throw BoardWriteRefused(BoardWriteProblem.notSame, known);
    default:
      return;
  }
}

/// Orders two versions by their numbers (1.10.0 after 1.9.2); what follows the numbers (a build's suffix) is not read.
@visibleForTesting
int compareFirmwareVersions(String a, String b) {
  List<int> parts(String v) => [for (final p in v.split('.').take(3)) int.tryParse(RegExp(r'^\d+').stringMatch(p) ?? '') ?? 0];
  final x = parts(a), y = parts(b);
  for (var i = 0; i < 3; i++) {
    final d = (i < x.length ? x[i] : 0).compareTo(i < y.length ? y[i] : 0);
    if (d != 0) return d;
  }
  return 0;
}

/// The name a backup of the board with [chip] taken [at] is kept under.
String boardBackupName(BoardProfile profile, EspChipInfo chip, DateTime at) {
  String two(int n) => n.toString().padLeft(2, '0');
  final stamp = '${at.year}${two(at.month)}${two(at.day)}-${two(at.hour)}${two(at.minute)}${two(at.second)}';
  return '${profile.key}-${chip.mac.replaceAll(':', '')}-$stamp.bin';
}

void _noOverlap(List<EspImage> images, List<FlashRegion> kept) {
  final sorted = [...images]..sort((a, b) => a.offset.compareTo(b.offset));
  for (var i = 0; i < sorted.length; i++) {
    final region = (offset: sorted[i].offset, size: sorted[i].bytes.length);
    if (i > 0 && sorted[i].offset < sorted[i - 1].offset + sorted[i - 1].bytes.length) {
      throw BoardInstallOverlap(sorted[i].offset);
    }
    if (kept.any((k) => flashOverlaps(k, region))) throw BoardInstallOverlap(sorted[i].offset);
  }
}
