// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Me's card and the two lines that stand in or beside one: the surface, radius and shadow of Me's own tokens.
import 'package:flutter/material.dart';
import 'package:schedule_board/schedule_board.dart' show TileShape;

import '../../l10n/context_l10n.dart';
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

/// One amount that stands for many, never across currencies: the calendar's block in the [color] of its state, with a sign
/// and a word, never colour alone.
class MeSum extends StatelessWidget {
  const MeSum({
    super.key,
    required this.word,
    required this.sign,
    required this.color,
    required this.amount,
    this.amountKey,
    this.said,
  });

  /// What the amount is: to pay, to receive.
  final String word;
  final IconData sign;
  final Color color;

  /// The amount as it is written, or what stands in its place while it is hidden.
  final String amount;
  final Key? amountKey;

  /// What a screen reader says for a hidden amount.
  final String? said;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context), text = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      label: context.l10n.labelWithValue(word, said ?? amount),
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: MeLayout.pillMinWidth),
        child: TileShape(
          color: color,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(MeSpace.s4, MeSpace.s2, MeSpace.s4, MeSpace.s2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: MeSpace.s1,
                  children: [
                    Icon(sign, size: MeSpace.s4, color: color),
                    Flexible(child: Text(word, style: text.bodySmall?.copyWith(color: t.text))),
                  ],
                ),
                Text(
                  amount,
                  key: amountKey,
                  style: text.titleLarge
                      ?.copyWith(color: t.text, fontFeatures: const [FontFeature.tabularFigures()])
                      .meDisplay,
                ),
              ],
            ),
          ),
        ),
      ),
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
