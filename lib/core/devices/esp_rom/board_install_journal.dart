// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5127 -- where a write to a board stands, kept on this device per port as it goes: the board (its MAC address), what
// is written (the action, the model, the package's version), where its backup is, which images read back, whether it
// was restarted, and the board's id once it said it. An install interrupted (the cable, the app, the computer) resumes
// on the same port from its last verified step: the backup is not taken again, an image that still reads back is not
// written again, and a board already restarted is only waited for. A board finished is remembered by its MAC address
// with the version it runs, so an update knows what it replaces.
// #5257 -- a board whose write is over but that has not shown yet that it works stays kept with its backup, by its MAC
// address, until it does: what it held before can be put back.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader, JsonShapeException;
import 'package:meta/meta.dart' show immutable;

import '../../storage/prefs_stores.dart';
import '../../trace/trace_logger.dart';

/// What is done to the board on a port.
enum BoardAction {
  /// Firmware and settings, as for a new board.
  install,

  /// Its use, its place and what it shows, without a write.
  configure,

  /// A newer package of the same model, keeping its identity, settings and unsettled sales.
  update,

  /// The same package again after a failed start or check, keeping the same.
  repair,

  /// #5257 -- what the board held before its last write, from its backup.
  restore;

  /// Whether the action writes the board's flash.
  bool get writes => this != configure;

  /// Whether the board keeps its settings (only an install writes them).
  bool get keepsSettings => this != install;
}

/// One write to a board, as far as it went.
@immutable
class BoardInstallRecord {
  const BoardInstallRecord({
    required this.port,
    required this.action,
    required this.profile,
    required this.version,
    required this.mac,
    this.backup,
    this.verified = const {},
    this.restarted = false,
    this.boardId,
    this.revision,
    this.replaces,
    this.backupAt,
    this.restartedAt,
  });

  final String port;
  final BoardAction action;

  /// The board model's profile key and the package's version.
  final String profile, version;

  /// The board's MAC address: an install resumes only on the same board.
  final String mac;

  /// Where the backup taken before the first write is kept; null before it was taken.
  final String? backup;

  /// The offsets of the images written and read back.
  final Set<int> verified;

  /// The board was restarted on what was written: what is left is to wait for it.
  final bool restarted;

  /// The board's id, once it said it (before the write, or after the restart).
  final String? boardId;

  /// The revision of the settings written with it; null when none were.
  final int? revision;

  /// #5257 -- the version the board ran before, when it was known: what a restore puts back.
  final String? replaces;

  /// #5257 -- when the backup was taken, and when the board was restarted on what was written, by this device's clock.
  final DateTime? backupAt, restartedAt;

  /// Whether this record is of the same write as one of [action], [profile] and [version] on the board [mac].
  bool sameWrite({required BoardAction action, required String profile, required String version, required String mac}) =>
      this.action == action && this.profile == profile && this.version == version && this.mac == mac;

  /// This record with what is given in its place; a [restartedAt] also says that the board was restarted.
  BoardInstallRecord copyWith({
    String? backup,
    DateTime? backupAt,
    Set<int>? verified,
    DateTime? restartedAt,
    String? boardId,
    String? replaces,
  }) => BoardInstallRecord(
    port: port,
    action: action,
    profile: profile,
    version: version,
    mac: mac,
    backup: backup ?? this.backup,
    verified: verified ?? this.verified,
    restarted: restarted || restartedAt != null,
    boardId: boardId ?? this.boardId,
    revision: revision,
    replaces: replaces ?? this.replaces,
    backupAt: backupAt ?? this.backupAt,
    restartedAt: restartedAt ?? this.restartedAt,
  );

  Map<String, Object?> toJson() => {
    'port': port,
    'action': action.name,
    'profile': profile,
    'version': version,
    'mac': mac,
    'backup': backup,
    'verified': ([...verified]..sort()),
    'restarted': restarted,
    'board': boardId,
    'revision': revision,
    'replaces': replaces,
    'backup_at': backupAt?.toUtc().toIso8601String(),
    'restarted_at': restartedAt?.toUtc().toIso8601String(),
  };

  /// The record in [r]; null when it is not one this app wrote.
  static BoardInstallRecord? fromJson(JsonReader r) {
    final action = BoardAction.values.where((a) => a.name == r.stringOrNull('action')).firstOrNull;
    final port = r.stringOrNull('port'), profile = r.stringOrNull('profile');
    final version = r.stringOrNull('version'), mac = r.stringOrNull('mac');
    if (action == null || port == null || profile == null || version == null || mac == null) return null;
    return BoardInstallRecord(
      port: port,
      action: action,
      profile: profile,
      version: version,
      mac: mac,
      backup: r.stringOrNull('backup'),
      verified: {for (final o in r.listOrAbsent('verified')) if (o is int) o},
      restarted: r.isTrue('restarted'),
      boardId: r.stringOrNull('board'),
      revision: r.intOrNull('revision'),
      replaces: r.stringOrNull('replaces'),
      backupAt: DateTime.tryParse(r.stringOrNull('backup_at') ?? ''),
      restartedAt: DateTime.tryParse(r.stringOrNull('restarted_at') ?? ''),
    );
  }
}

/// A board finished on this device: the version it runs and its id.
typedef BoardInstalled = ({String version, String? boardId});

/// Where the writes are kept: an unfinished one per port, a finished one per board.
abstract interface class BoardInstallJournal {
  Future<BoardInstallRecord?> unfinished(String port);

  /// Every unfinished write, on any port.
  Future<List<BoardInstallRecord>> unfinishedAll();

  Future<void> keep(BoardInstallRecord record);

  /// The write on [record]'s port is finished: it is no longer resumed, and the board is remembered. #5257: with its
  /// backup when it is [unproven], the board having not shown yet that it works.
  Future<void> finish(BoardInstallRecord record, {bool unproven = false});

  /// The write on [port] is given up: nothing is resumed there. #5257: what it had begun to write stays kept with its
  /// backup.
  Future<void> drop(String port);

  /// #5257 -- the boards written and not proven yet, each with its backup.
  Future<List<BoardInstallRecord>> kept();

  /// #5257 -- the board [mac] works: it is kept no more.
  Future<void> settle(String mac);

  /// #5257 -- [record]'s backup was written back: the board runs the version it ran before, when that was known.
  Future<void> restored(BoardInstallRecord record);

  Future<BoardInstalled?> installed(String mac);
}

/// The journal on this device.
class SharedBoardInstallJournal implements BoardInstallJournal {
  const SharedBoardInstallJournal();

  static const _store = PrefsStringStore('board_install_journal');

  Future<BoardInstalls> _read() async {
    final raw = await _store.read();
    final open = <String, BoardInstallRecord>{}, kept = <String, BoardInstallRecord>{};
    final done = <String, BoardInstalled>{};
    if (raw == null) return (open: open, kept: kept, done: done);
    try {
      final r = JsonReader.of(jsonDecode(raw), context: 'board_install_journal');
      for (final row in r.listOrAbsent('open')) {
        if (BoardInstallRecord.fromJson(JsonReader.orEmpty(row, context: 'board_install_journal.open')) case final rec?) {
          open[rec.port] = rec;
        }
      }
      for (final row in r.listOrAbsent('kept')) {
        if (BoardInstallRecord.fromJson(JsonReader.orEmpty(row, context: 'board_install_journal.kept')) case final rec?) {
          kept[rec.mac] = rec;
        }
      }
      for (final row in r.listOrAbsent('done')) {
        final d = JsonReader.orEmpty(row, context: 'board_install_journal.done');
        final mac = d.stringOrNull('mac'), version = d.stringOrNull('version');
        if (mac != null && version != null) done[mac] = (version: version, boardId: d.stringOrNull('board'));
      }
    } on FormatException catch (e, st) {
      // a journal that cannot be read resumes nothing: the next write starts from its beginning
      TraceLogger.instance.warn('devices', 'the board install journal cannot be read', error: e, stackTrace: st);
    } on JsonShapeException catch (e, st) {
      TraceLogger.instance.warn('devices', 'the board install journal is of another shape', error: e, stackTrace: st);
    }
    return (open: open, kept: kept, done: done);
  }

  /// Changes what is kept by [change], read and written as one.
  Future<void> _change(void Function(BoardInstalls j) change) async {
    final j = await _read();
    change(j);
    await _store.write(
      jsonEncode({
        'open': [for (final r in j.open.values) r.toJson()],
        'kept': [for (final r in j.kept.values) r.toJson()],
        'done': [
          for (final MapEntry(key: mac, value: d) in j.done.entries) {'mac': mac, 'version': d.version, 'board': d.boardId},
        ],
      }),
    );
  }

  @override
  Future<BoardInstallRecord?> unfinished(String port) async => (await _read()).open[port];

  @override
  Future<List<BoardInstallRecord>> unfinishedAll() async => [...(await _read()).open.values];

  @override
  Future<List<BoardInstallRecord>> kept() async => [...(await _read()).kept.values];

  @override
  Future<void> keep(BoardInstallRecord record) => _change((j) => j.open[record.port] = record);

  @override
  Future<void> finish(BoardInstallRecord record, {bool unproven = false}) => _change((j) => j.finish(record, unproven: unproven));

  @override
  Future<void> drop(String port) => _change((j) => j.drop(port));

  @override
  Future<void> settle(String mac) => _change((j) => j.kept.remove(mac));

  @override
  Future<void> restored(BoardInstallRecord record) => _change((j) => j.restored(record));

  @override
  Future<BoardInstalled?> installed(String mac) async => (await _read()).done[mac];
}

/// The writes kept: the unfinished by port, the unproven and the finished by board.
typedef BoardInstalls = ({
  Map<String, BoardInstallRecord> open,
  Map<String, BoardInstallRecord> kept,
  Map<String, BoardInstalled> done,
});

/// #5257 -- what each step does to them.
extension BoardInstallsSteps on BoardInstalls {
  void finish(BoardInstallRecord record, {required bool unproven}) {
    open.remove(record.port);
    done[record.mac] = (version: record.version, boardId: record.boardId);
    if (unproven && record.backup != null) {
      kept[record.mac] = record;
    } else {
      kept.remove(record.mac);
    }
  }

  void drop(String port) {
    final left = open.remove(port);
    // begun: the board may hold half of it, and its backup is the way back
    if (left != null && left.backup != null) kept[left.mac] = left;
  }

  void restored(BoardInstallRecord record) {
    open.removeWhere((_, r) => r.mac == record.mac);
    kept.remove(record.mac);
    switch (record.replaces) {
      case final version?:
        done[record.mac] = (version: version, boardId: record.boardId);
      case null:
        done.remove(record.mac);
    }
  }
}
