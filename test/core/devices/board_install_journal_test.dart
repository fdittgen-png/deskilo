// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5257 -- the journal of board writes on this device: a board not proven yet is kept with its backup across a restart
// of the app, until it works, is written back, or is written again (made-up values only).
import 'package:deskilo/core/devices/esp_rom/board_install_journal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _written = BoardInstallRecord(
  port: '/dev/cu.usbserial-0001',
  action: BoardAction.update,
  profile: 'ideaspark_st7789_v1',
  version: '1.6.0',
  mac: '24:0a:c4:12:34:56',
  backup: 'held.bin',
  backupAt: DateTime.utc(2026, 12, 18, 9),
  verified: const {0x1000, 0x8000},
  restarted: true,
  restartedAt: DateTime.utc(2026, 12, 18, 9, 4),
  boardId: 'a2fa6c72-0000-4000-8000-00000000000a',
  replaces: '1.5.0',
);

void main() {
  const journal = SharedBoardInstallJournal();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a board not proven is read back whole, and no longer resumed', () async {
    await journal.keep(_written);
    await journal.finish(_written, unproven: true);
    expect(await journal.unfinished(_written.port), isNull);
    expect((await journal.kept()).single.toJson(), _written.toJson());
    expect((await journal.installed(_written.mac))?.version, '1.6.0');
  });

  test('a board that works is kept no more', () async {
    await journal.finish(_written, unproven: true);
    await journal.settle(_written.mac);
    expect(await journal.kept(), isEmpty);
    await journal.finish(_written, unproven: true);
    await journal.finish(_written);
    expect(await journal.kept(), isEmpty);
  });

  test('a write given up is not resumed, and keeps the backup it took', () async {
    await journal.keep(_written);
    await journal.drop(_written.port);
    expect(await journal.unfinishedAll(), isEmpty);
    expect((await journal.kept()).single.backup, 'held.bin');
  });

  test('a board written back runs the version it ran before', () async {
    await journal.finish(_written, unproven: true);
    await journal.restored(_written);
    expect(await journal.kept(), isEmpty);
    expect((await journal.installed(_written.mac))?.version, '1.5.0');
  });
}
