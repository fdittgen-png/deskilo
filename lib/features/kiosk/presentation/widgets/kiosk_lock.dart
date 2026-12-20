// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../device_pin.dart';

/// The wall tablet's lockdown: system bars hidden and the app pinned for as long as it is mounted, so nothing else
/// can be opened on the tablet. The kiosk route holds the only one, around whichever surface the tablet shows (the
/// plan, the door, or the message that there is nothing to check in to); leaving kiosk mode is restarting the tablet.
class KioskLock extends StatefulWidget {
  const KioskLock({super.key, required this.child});

  final Widget child;

  @override
  State<KioskLock> createState() => _KioskLockState();
}

class _KioskLockState extends State<KioskLock> {
  @override
  void initState() {
    super.initState();
    unawaited(
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky),
    );
    unawaited(KioskDevicePin.pin());
  }

  @override
  void dispose() {
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    unawaited(KioskDevicePin.unpin());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
