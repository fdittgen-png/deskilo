// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5257 -- what the server last heard of the business's boards reaches the installer, which ends the wait of a board
// heard with the firmware written; a server that does not answer leaves the boards kept (made-up values only).
import 'package:deskilo/core/devices/connected_boards_provider.dart';
import 'package:deskilo/core/devices/device_board.dart';
import 'package:deskilo/core/devices/device_code.dart';
import 'package:deskilo/core/devices/esp_rom/board_install_journal.dart';
import 'package:deskilo/features/money/providers/board_install_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'board_setup_fakes.dart';

const _kept = BoardInstallRecord(
  port: '/dev/cu.usbserial-0001',
  action: BoardAction.update,
  profile: 'ideaspark_st7789_v1',
  version: '1.6.0',
  mac: '24:0a:c4:12:34:56',
  backup: 'held.bin',
);

class _Boards implements TillBoardPort {
  _Boards(this.answer);

  final Future<List<TillBoard>> Function() answer;

  @override
  Future<List<TillBoard>> boards(String workspaceId) => answer();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The boards kept, read until nothing moves any more.
Future<(FakeInstaller, List<BoardInstallRecord>)> _read(Future<List<TillBoard>> Function() answer) async {
  final installer = FakeInstaller()..unproven = const [_kept];
  final container = ProviderContainer(
    overrides: [
      boardInstallerProvider.overrideWithValue(installer),
      deviceScopeProvider.overrideWithValue((workspaceId: 'ws-1', owner: true)),
      tillBoardPortProvider.overrideWithValue(_Boards(answer)),
    ],
  );
  addTearDown(container.dispose);
  container.listen(keptBoardsProvider, (_, _) {});
  await container.read(keptBoardsProvider.future);
  await pumpEventQueue();
  return (installer, await container.read(keptBoardsProvider.future));
}

void main() {
  test('each board is told with its firmware and when the server heard it', () async {
    final at = DateTime.utc(2026, 12, 18, 9, 5);
    final (installer, _) = await _read(
      () async => [
        TillBoard(
          id: 'b1',
          tillId: 't1',
          tillName: 'Front counter',
          deviceId: 'a2fa6c72-0000-4000-8000-00000000000a',
          profile: BoardProfile.ideaspark,
          fingerprint: 'AB12-CD34',
          firmware: '1.6.0',
          status: TillBoardStatus.paired,
          lastSeen: at,
        ),
      ],
    );
    expect(installer.heard, [(boardId: 'a2fa6c72-0000-4000-8000-00000000000a', firmware: '1.6.0', at: at)]);
  });

  test('a server that does not answer leaves them kept', () async {
    final (installer, kept) = await _read(() => Future.error(StateError('no answer')));
    expect(installer.heard, isEmpty);
    expect(kept, [_kept]);
  });
}
