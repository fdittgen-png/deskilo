// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The keyboard stays where the person was. With the accessibility tree on, a browser takes the focus to the page itself
// when the element that had it goes, as it does when a menu, a question or a panel opens or is laid out anew. The app is
// then told that its window lost the keyboard, and gives it to its very first button when it comes back: Esc closed
// nothing, and a screen reader began again at the top.
import 'dart:async';
import 'dart:ui' show ViewFocusDirection, ViewFocusEvent, ViewFocusState;

import 'package:flutter/widgets.dart';

import '../browser/browser_facts.dart';

/// Gives the focus back to what had it when the browser, not the person, took it out of the app.
class ViewFocusKeeper extends StatefulWidget {
  const ViewFocusKeeper({super.key, required this.child, this.leftToNothing = browserFocusOnNothing});

  final Widget child;

  /// Whether the page in the browser still has the keyboard, but nothing on it. False for a person who went to another
  /// window or to the address: they keep it there.
  final bool Function() leftToNothing;

  @override
  State<ViewFocusKeeper> createState() => _ViewFocusKeeperState();
}

/// Remembers what has the focus, and answers each change of the window's own.
class _ViewFocusKeeperState extends State<ViewFocusKeeper> with WidgetsBindingObserver {
  /// What had the focus last inside the app: a control, or the panel in front.
  FocusNode? _held;

  /// Whether the browser took the focus and the window has not got it back yet.
  bool _taken = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    FocusManager.instance.addListener(_remember);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_remember);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _remember() {
    final now = FocusManager.instance.primaryFocus;
    if (now != null && now != FocusManager.instance.rootScope) _held = now;
  }

  /// The framework answers the same event first and asks for its own choice; the last one asked for holds.
  @override
  void didChangeViewFocus(ViewFocusEvent event) {
    if (event.viewId != View.of(context).viewId) return;
    switch (event.state) {
      case ViewFocusState.unfocused when widget.leftToNothing():
        _taken = true;
        _held = _asked() ?? _held;
        _giveBack();
        // after the browser is done with the element it takes away
        scheduleMicrotask(_askForWindow);
      case ViewFocusState.focused when _taken:
        _taken = false;
        _giveBack();
      case _:
        _taken = false;
    }
  }

  /// What was asked to have the focus and has not got it yet; null when that is what is held. A panel asks for it while
  /// its first frame is built, the same frame takes the pressed button away, and the focus itself moves only after it:
  /// given back to the button, it would lie under the panel. The scopes know at once which of their children is next.
  FocusNode? _asked() {
    FocusNode node = FocusManager.instance.rootScope;
    while (node is FocusScopeNode && node.focusedChild != null) {
      node = node.focusedChild!;
      if (node == _held) return null;
    }
    return node == FocusManager.instance.rootScope ? null : node;
  }

  /// Gives the focus to what is held, where that is still on the page.
  void _giveBack() {
    final held = _held;
    if (held != null && (held.context?.mounted ?? false) && held.canRequestFocus) held.requestFocus();
  }

  /// Puts the browser's focus on the app again, where nothing else on the page asked for it meanwhile.
  void _askForWindow() {
    if (!mounted || !_taken) return;
    WidgetsBinding.instance.platformDispatcher.requestViewFocusChange(
      viewId: View.of(context).viewId,
      state: ViewFocusState.focused,
      direction: ViewFocusDirection.undefined,
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
