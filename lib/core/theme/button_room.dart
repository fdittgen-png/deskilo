// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The room a button keeps above and below its words. Material gives a button a height for one line and none around it: two
// lines, or large text, then touch its edges. The themes of the app's pages and of Me both take it from here.
import 'package:flutter/material.dart';

/// The room above and below a button's words: small enough that a button of one line keeps the height it has.
const double _buttonRoom = 6;

/// [style] with [_buttonRoom] above and below whatever the button shows, so the button grows with its words.
ButtonStyle withButtonRoom([ButtonStyle? style]) =>
    (style ?? const ButtonStyle()).copyWith(foregroundBuilder: _roomAboveAndBelow);

/// Draws the words of a button with the room around them; the padding at its sides stays the button's own.
Widget _roomAboveAndBelow(BuildContext context, Set<WidgetState> states, Widget? child) =>
    Padding(padding: const EdgeInsets.symmetric(vertical: _buttonRoom), child: child);
