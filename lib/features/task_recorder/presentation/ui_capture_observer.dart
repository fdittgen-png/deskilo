// SPDX-License-Identifier: AGPL-3.0-or-later
// The navigator's window-event adapter.
import 'package:flutter/widgets.dart';

import '../../../core/observe/task_observer.dart';

/// #2142 — reports windows pushed and popped on the navigator it watches
/// to whoever listens; does nothing while nobody does.
class RecorderWindowObserver extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) taskObserver.windowChanged(opened: true);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) taskObserver.windowChanged(opened: false);
  }
}
