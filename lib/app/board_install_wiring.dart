// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4466 -- the app's wiring for installing a board from Settings › Devices: the board reaches the installation the app is
// signed in to, with that installation's public key, and is written over this computer's serial ports.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../core/backend/data/installation_public_key.dart';
import '../core/devices/device_code.dart' show BoardProfile;
import '../core/devices/esp_rom/board_install.dart';
import '../core/devices/esp_rom/usb_esp_serial.dart';
import '../core/devices/usb_serial.dart';
import '../features/money/providers/board_install_providers.dart';
import '../features/money/providers/usb_link_providers.dart';
import '../features/workspace/providers/operation_context_providers.dart';

/// The installation the app is signed in to, as a board reaches it; none while its public key is not known.
final Override boardInstallTargetFromApp = boardInstallTargetProvider.overrideWith(
  (ref) => installationPublicEndpoint(ref.watch(selectedWorkspaceClientProvider)),
);

/// This computer's serial ports as the installer writes a board on them; none where it has none (the web) or where a
/// port cannot set its control lines yet (a phone's USB host, whose ports the person allows one by one).
final Override boardInstallerFromApp = boardInstallerProvider.overrideWith((ref) {
  final ports = usbSerialPorts();
  if (ports == null || ports is UsbSerialAccess) return null;
  final host = ref.read(usbLinkHostProvider);
  // #5125 -- the port is lent to the installer, released when it ends however it ends, and the board written is taken
  // on its link port as it starts, without a second Connect
  return (path, job, {step, progress}) => host.lend(path, () async {
    final port = ports.open(path);
    try {
      if (port is! UsbSerialLines) throw UnsupportedError('this port cannot set its control lines');
      await installBoard(UsbEspSerial(port), job, step: step, progress: progress);
    } finally {
      await port.close();
    }
  }, adopt: BoardProfile.values.where((p) => p.key == job.boardProfile).firstOrNull);
});
