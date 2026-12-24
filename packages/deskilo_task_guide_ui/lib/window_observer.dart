// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/widgets.dart';

/// Says when a dialog, a sheet or a menu opens or closes on the navigator it
/// watches; pages pass it by.
class WindowObserver extends NavigatorObserver {
  /// An observer that tells [onChanged].
  WindowObserver(this.onChanged);

  /// Told each window that was opened or closed.
  final void Function({required bool opened}) onChanged;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) onChanged(opened: true);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) onChanged(opened: false);
  }
}
