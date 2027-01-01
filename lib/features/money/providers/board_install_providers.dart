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
      return board == null ? null : board.pending != null;
    } on Object catch (e, st) {
      TraceLogger.instance.warn('devices', 'what a board owes cannot be asked', error: e, stackTrace: st);
      return null;
    }
  };
});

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
