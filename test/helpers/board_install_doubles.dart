// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5127 -- the board writer's journal and backups kept in memory, for the tests (made-up values only).
import 'dart:io' show FileSystemException;
import 'dart:typed_data';

import 'package:deskilo/core/devices/esp_rom/board_backup.dart';
import 'package:deskilo/core/devices/esp_rom/board_install_journal.dart';

/// The journal in memory.
class InMemoryBoardInstallJournal implements BoardInstallJournal {
  final open = <String, BoardInstallRecord>{};
  final unproven = <String, BoardInstallRecord>{};
  final done = <String, BoardInstalled>{};

  BoardInstalls get _all => (open: open, kept: unproven, done: done);

  @override
  Future<BoardInstallRecord?> unfinished(String port) async => open[port];

  @override
  Future<List<BoardInstallRecord>> unfinishedAll() async => [...open.values];

  @override
  Future<void> keep(BoardInstallRecord record) async => open[record.port] = record;

  @override
  Future<void> finish(BoardInstallRecord record, {bool unproven = false}) async => _all.finish(record, unproven: unproven);

  @override
  Future<void> drop(String port) async => _all.drop(port);

  @override
  Future<List<BoardInstallRecord>> kept() async => [...unproven.values];

  @override
  Future<void> settle(String mac) async => unproven.remove(mac);

  @override
  Future<void> restored(BoardInstallRecord record) async => _all.restored(record);

  @override
  Future<BoardInstalled?> installed(String mac) async => done[mac];
}

/// The backups kept in memory.
class InMemoryBoardBackups implements BoardBackupStore {
  final kept = <String, Uint8List>{};
  final keptAt = <String, DateTime>{};

  /// Set by a test: the next keep fails as a full disk does.
  bool full = false;

  /// The time a backup kept now is said kept at.
  DateTime now = DateTime(2026);

  @override
  Future<String> keep(String name, Uint8List bytes) async {
    if (full) throw const FileSystemException('no space left');
    kept[name] = Uint8List.fromList(bytes);
    keptAt[name] = now;
    return name;
  }

  @override
  Future<bool> has(String where) async => kept.containsKey(where);

  @override
  Future<Uint8List> read(String where) async => kept[where] ?? (throw const BoardBackupUnreadable());

  @override
  Future<void> remove(String where) async {
    kept.remove(where);
    keptAt.remove(where);
  }

  @override
  Future<void> expire(Duration retention, DateTime now) async {
    for (final name in [...kept.keys]) {
      if (now.difference(keptAt[name]!) > retention) await remove(name);
    }
  }
}
