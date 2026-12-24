// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Me's card and the two lines that stand in or beside one: the surface, radius and shadow of Me's own tokens.
import 'package:flutter/material.dart';

import 'me_tokens.dart';

/// A block of Me on its own surface; [hero] fills it with Me's accent, for the one card a page leads with.
class MeCard extends StatelessWidget {
  const MeCard({super.key, required this.child, this.hero = false});

  final Widget child;
  final bool hero;

  /// Draws the surface; words and glyphs in a hero take the colour that is read on the accent.
  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context);
    final inside = Material(
      type: MaterialType.transparency,
      child: Padding(padding: const EdgeInsets.all(MeSpace.s4), child: child),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: hero ? t.accent : t.surface,
        borderRadius: MeRadius.cardAll,
        border: hero ? null : Border.all(color: t.decorativeBorder),
        boxShadow: MeElevation.e1(t),
      ),
      child: hero
          ? DefaultTextStyle.merge(
              style: TextStyle(color: t.onAccent),
              child: IconTheme.merge(data: IconThemeData(color: t.onAccent), child: inside),
            )
          : inside,
    );
  }
}

/// The small heading of a card, a heading for a screen reader too.
class MeCardLabel extends StatelessWidget {
  const MeCardLabel(this.text, {super.key});

  final String text;

  /// Draws the heading.
  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelLarge?.meSelected.copyWith(color: MeTokens.of(context).secondaryText),
    ),
  );
}

/// A line that says all is well, quietly: a tick and the words.
class MeAllClear extends StatelessWidget {
  const MeAllClear(this.text, {super.key});

  final String text;

  /// Draws the line.
  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context);
    return Row(
      children: [
        Icon(Icons.check, size: MeSpace.s5, color: t.accent),
        const SizedBox(width: MeSpace.s3),
        Expanded(child: Text(text, style: TextStyle(color: t.secondaryText))),
      ],
    );
  }
}
