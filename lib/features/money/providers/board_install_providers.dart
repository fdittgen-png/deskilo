// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- what installing a board from Settings › Devices needs from outside the screen: where the board will reach its
// business (the server the app is signed in to and its public key), the way to write a board on a port of this
// computer, and the files the person picks as the package. Unwired there is no target and no installer (tests and the
// Demo never reach the machine's ports); the app wires them (board_install_wiring.dart).
import 'package:file_selector/file_selector.dart' show XFile, openFiles;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart' show visibleForTesting;

import '../../../core/devices/data/firmware_package_files.dart';
import '../../../core/devices/data/firmware_package_pick.dart';
import '../../../core/devices/esp_rom/board_install.dart';
import '../../../core/devices/esp_rom/firmware_package.dart';

/// Where an installed board reaches its business: the server's address and its public key.
typedef BoardInstallTarget = ({String server, String publicKey});

final boardInstallTargetProvider = Provider<BoardInstallTarget?>((ref) => null);

/// Writes [job] on the board at the port [path], telling [step] each step and [progress] the bytes written.
typedef BoardInstaller =
    Future<void> Function(
      String path,
      BoardInstallJob job, {
      void Function(BoardInstallStep step)? step,
      void Function(int written, int total)? progress,
    });

final boardInstallerProvider = Provider<BoardInstaller?>((ref) => null);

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
