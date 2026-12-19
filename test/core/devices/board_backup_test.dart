// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5127 -- a board's backup on this computer: never the board's bytes as they were on disk, only this user may read the
// file, a backup whose key is missing or another is refused (never read as it lies), and a backup is deleted on demand
// and once older than the retention (made-up bytes only).
@TestOn('mac-os || linux')
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/core/backend/auth_secret_store.dart';
import 'package:deskilo/core/devices/esp_rom/board_backup.dart';
import 'package:flutter_test/flutter_test.dart';

class _Secrets implements AuthSecretStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// What a board's flash holds, settings and all: a run of text that must never be on disk as it is.
final _flash = Uint8List.fromList([
  ...'wifi_pass=not-a-real-pass;refresh=not-a-real-token;'.codeUnits,
  for (var i = 0; i < 4096; i++) (i * 31) & 0xff,
]);

bool _contains(List<int> haystack, List<int> needle) {
  for (var i = 0; i + needle.length <= haystack.length; i++) {
    var j = 0;
    while (j < needle.length && haystack[i + j] == needle[j]) {
      j++;
    }
    if (j == needle.length) return true;
  }
  return false;
}

void main() {
  late Directory root;
  late _Secrets secrets;
  late FileBoardBackups backups;

  setUp(() {
    root = Directory.systemTemp.createTempSync('board-backups-');
    secrets = _Secrets();
    backups = FileBoardBackups(secrets: secrets, root: () async => root);
  });

  tearDown(() => root.deleteSync(recursive: true));

  test('kept encrypted, in a file only this user reads, and read back whole', () async {
    final where = await backups.keep('board-1.bin', _flash);
    final onDisk = File(where).readAsBytesSync();
    expect(_contains(onDisk, 'not-a-real-pass'.codeUnits), isFalse);
    expect(_contains(onDisk, _flash.sublist(0, 64)), isFalse);
    expect(File(where).statSync().mode & 0x1ff, 0x180); // rw------- (0600)
    expect(Directory(File(where).parent.path).statSync().mode & 0x1ff, 0x1c0); // rwx------ (0700)
    expect(await backups.read(where), _flash);
    expect(await backups.has(where), isTrue);
  });

  test('a backup whose key is missing is refused, and not taken for one', () async {
    final where = await backups.keep('board-1.bin', _flash);
    secrets.values.clear();
    await expectLater(backups.read(where), throwsA(isA<BoardBackupUnreadable>()));
    expect(await backups.has(where), isFalse);
  });

  test('a backup under another key, or changed on disk, is refused', () async {
    final where = await backups.keep('board-1.bin', _flash);
    final key = secrets.values.keys.single;
    secrets.values[key] = 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=';
    await expectLater(backups.read(where), throwsA(isA<BoardBackupUnreadable>()));
    final other = _Secrets();
    final mine = FileBoardBackups(secrets: other, root: () async => root);
    final again = await mine.keep('board-2.bin', _flash);
    final bytes = File(again).readAsBytesSync()..[40] ^= 0x01;
    File(again).writeAsBytesSync(bytes);
    await expectLater(mine.read(again), throwsA(isA<BoardBackupUnreadable>()));
  });

  test('removed on demand; older than the retention, deleted', () async {
    final gone = await backups.keep('board-1.bin', _flash);
    await backups.remove(gone);
    expect(File(gone).existsSync(), isFalse);
    await backups.remove(gone); // nothing when it is gone already

    final old = await backups.keep('board-old.bin', _flash);
    final recent = await backups.keep('board-new.bin', _flash);
    final now = DateTime(2026, 12, 18, 9);
    File(old).setLastModifiedSync(now.subtract(const Duration(days: 9)));
    File(recent).setLastModifiedSync(now.subtract(const Duration(days: 1)));
    await backups.expire(const Duration(days: 7), now);
    expect(File(old).existsSync(), isFalse);
    expect(File(recent).existsSync(), isTrue);
  });
}
