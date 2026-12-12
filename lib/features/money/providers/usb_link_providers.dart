// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4906 -- this computer as the host of boards on its cables, for Settings › Devices. Unwired it hosts nothing (tests and
// the Demo never reach the machine's ports); the app wires this computer's serial ports, its way to the installation and
// the installation it is signed in to, the only place a board's stream may go (usbLinkHostFromApp, till_wiring.dart).
// Kept while the app runs, so a board stays connected while its owner moves between pages.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/devices/usb_link_host.dart';

final usbLinkHostProvider = Provider<UsbLinkHost>((ref) {
  final host = UsbLinkHost(ports: null, connect: null, installationHost: () => '');
  ref.onDispose(host.dispose);
  return host;
});
