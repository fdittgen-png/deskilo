// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S8 -- an item's own keys in Me: E does what it asks, S reminds tomorrow, X declines. The shell answers the key
// and asks the item the keyboard is in; an item answers with MeItemKeys, and one with no such action lets the key pass
// to the item around it. The keys are the registry's (core/shortcuts/app_shortcuts.dart, ShortcutReach.me).
import 'package:flutter/widgets.dart';

/// What an item's key asks of it.
enum MeItemAct { main, snooze, decline }

/// An item's key, sent to the item the keyboard is in.
class MeItemIntent extends Intent {
  const MeItemIntent(this.act);

  final MeItemAct act;

  /// Sends [act] to the item the keyboard is in: whether an item answered.
  static bool sendToFocused(MeItemAct act) {
    final at = FocusManager.instance.primaryFocus?.context;
    return at != null && Actions.maybeInvoke(at, MeItemIntent(act)) != null;
  }
}

class _MeItemAction extends Action<MeItemIntent> {
  _MeItemAction(this.acts);

  final Map<MeItemAct, VoidCallback> acts;

  @override
  bool isEnabled(MeItemIntent intent) => acts.containsKey(intent.act);

  @override
  Object? invoke(MeItemIntent intent) {
    acts[intent.act]!();
    return true;
  }
}

/// [child], answering the item keys it has an action for.
class MeItemKeys extends StatelessWidget {
  const MeItemKeys({super.key, required this.acts, required this.child});

  final Map<MeItemAct, VoidCallback> acts;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Actions(actions: {MeItemIntent: _MeItemAction(acts)}, child: child);
}
