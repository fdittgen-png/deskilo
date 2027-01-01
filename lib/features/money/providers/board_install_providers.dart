// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- what installing a board from Settings › Devices needs from outside the screen: where the board will reach its
// business (the server the app is signed in to and its public key), the way to write a board on a port of this
// computer (#5127: and to update, repair and configure it), and the files the person picks as the package. Unwired there is no target and no installer (tests and the
// Demo never reach the machine's ports); the app wires them (board_install_wiring.dart).
import 'package:file_selector/file_selector.dart' show XFile, openFiles;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart' show visibleForTesting;

import '../../../core/devices/board_setup.dart';
import '../../../core/devices/connected_boards_provider.dart';
import '../../../core/devices/data/firmware_package_files.dart';
import '../../../core/devices/data/firmware_package_pick.dart';
import '../../../core/devices/esp_rom/board_install.dart' show BoardPaymentLookup;
import '../../../core/devices/esp_rom/board_install_journal.dart' show BoardInstallRecord;
import '../../../core/devices/esp_rom/firmware_package.dart';
import '../../../core/trace/trace_logger.dart';

/// Where an installed board reaches its business: the server's address and its public key.
typedef BoardInstallTarget = ({String server, String publicKey});

final boardInstallTargetProvider = Provider<BoardInstallTarget?>((ref) => null);

/// #5127 -- Install, Update, Repair and Configure on a port of this computer (board_setup.dart).
final boardInstallerProvider = Provider<BoardInstaller?>((ref) => null);

/// #5257 -- whether the server shows a payment the board has not settled, asked before an install removes what it holds;
/// null where the business has no such board, or its boards cannot be read now.
final boardPaymentProvider = Provider<BoardPaymentLookup>((ref) {
  return (boardId) async {
    final workspaceId = ref.read(deviceScopeProvider).workspaceId;
    if (workspaceId == null) return null;
    try {
      final boards = await ref.read(tillBoardPortProvider).boards(workspaceId);
      final board = boards.where((b) => b.deviceId.toLowerCase() == boardId.toLowerCase()).firstOrNull;
      return board == null ? null : (since: board.pending?.since);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('devices', 'what a board owes cannot be asked', error: e, stackTrace: st);
      return null;
    }
  };
});

/// #5257 -- the boards written on this device that have not shown yet that they work, each with its backup; read again
/// once the server said which of them it heard.
final keptBoardsProvider = AsyncNotifierProvider.autoDispose<KeptBoards, List<BoardInstallRecord>>(
  KeptBoards.new,
  retry: (_, _) => null,
  name: 'keptBoardsProvider',
);

class KeptBoards extends AsyncNotifier<List<BoardInstallRecord>> {
  @override
  Future<List<BoardInstallRecord>> build() async {
    ref.watch(_boardProofProvider);
    return await ref.watch(boardInstallerProvider)?.kept() ?? const [];
  }

  /// The person says that [board] works.
  Future<void> works(BoardInstallRecord board) => _then(ref.read(boardInstallerProvider)?.works(board));

  /// The board [boardId] is forgotten on this device.
  Future<void> forget(String boardId) => _then(ref.read(boardInstallerProvider)?.forgetBoard(boardId));

  /// A task on a board ended: they are read again.
  void again() => ref.invalidateSelf();

  Future<void> _then(Future<void>? change) async {
    await change;
    if (ref.mounted) ref.invalidateSelf();
  }
}

/// #5257 -- tells the installer what the server heard of the business's boards: one heard with the firmware written
/// works, and its backup goes.
final _boardProofProvider = FutureProvider.autoDispose<void>((ref) async {
  final installer = ref.watch(boardInstallerProvider);
  final workspaceId = ref.watch(deviceScopeProvider.select((s) => s.workspaceId));
  if (installer == null || workspaceId == null) return;
  final boards = await ref.watch(connectedTillBoardsProvider(workspaceId).future);
  await installer.seen([for (final b in boards) (boardId: b.deviceId, firmware: b.firmware, at: b.lastSeen)]);
}, retry: (_, _) => null, name: '_boardProofProvider');

/// The files the person picks as a package, not yet read; empty when nothing is picked.
@visibleForTesting
typedef BoardPackagePicker = Future<List<XFile>> Function();

@visibleForTesting
final boardPackagePickerProvider = Provider<BoardPackagePicker>((ref) => openFiles);

/// The package the person picks, read and checked; null when nothing is picked. Throws [FirmwarePackageRefused] when the
/// files are not a package, name one file twice, or lack an image it names, or an image is not the length it declares
/// (said before any image is read).
final boardPackageProvider = Provider<Future<FirmwarePackageFiles?> Function()>((ref) {
  final pick = ref.watch(boardPackagePickerProvider);
  return () async {
    final picked = await pick();
    return picked.isEmpty ? null : readFirmwarePackageFiles(await readPickedPackage(picked));
  };
});
