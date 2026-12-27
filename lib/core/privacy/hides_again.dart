// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person asked to see is shown to them, there and then. Once the app was out of sight or another account signed in,
// nobody knows any more who looks at the screen: it is hidden again.
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../lifecycle/app_foreground.dart';
import '../session/session_source.dart';

/// For the state of a widget that shows a private value when asked: it says through [hideAgain] when to forget that.
mixin HidesAgain<W extends ConsumerStatefulWidget> on ConsumerState<W> {
  late final VoidCallback _stopListening;

  /// Forgets that the person asked to see it. Called when the app goes out of sight, not for a system sheet over it, and
  /// when the account that was signed in is not any more.
  void hideAgain();

  @override
  void initState() {
    super.initState();
    _stopListening = onLeaveForeground(hideAgain);
    ref.listenManual(sessionStateProvider.select((session) => session.value), (before, now) {
      // the first answer of the session is not a change of the account
      if (before != null) hideAgain();
    });
  }

  @override
  void dispose() {
    _stopListening();
    super.dispose();
  }
}
