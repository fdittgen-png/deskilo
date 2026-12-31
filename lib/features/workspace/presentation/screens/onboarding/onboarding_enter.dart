// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Enter goes on to the next screen of the creation.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../../core/ui/offer_autocomplete.dart';

/// Runs [onEnter] when Enter is pressed on a field or a choice of [child]. A button, a list to unfold and a search with its
/// suggestions keep the key for themselves.
class OnboardingEnter extends StatelessWidget {
  const OnboardingEnter({required this.onEnter, required this.child, super.key});

  /// Null while the screen is not complete.
  final VoidCallback? onEnter;
  final Widget child;

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onKeyEvent: (_, event) {
      final enter = event.logicalKey == LogicalKeyboardKey.enter || event.logicalKey == LogicalKeyboardKey.numpadEnter;
      if (event is! KeyDownEvent || !enter || onEnter == null || !_isOnAnswer()) return KeyEventResult.ignored;
      onEnter!();
      return KeyEventResult.handled;
    },
    child: child,
  );

  /// Whether the focus is in a field or on a choice.
  static bool _isOnAnswer() {
    var answer = false, keeps = false;
    bool look(Widget widget) {
      answer = answer ||
          widget is EditableText ||
          widget is RawRadio ||
          widget is RadioListTile ||
          widget is CheckboxListTile ||
          widget is SwitchListTile;
      keeps = keeps || widget is OfferAutocomplete || widget is ButtonStyleButton;
      return widget is! OnboardingEnter;
    }

    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused == null) return false;
    look(focused.widget);
    focused.visitAncestorElements((element) => look(element.widget));
    return answer && !keeps;
  }
}
