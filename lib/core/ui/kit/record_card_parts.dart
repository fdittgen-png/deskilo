// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a record's card on a phone is made of where it says a figure. Words
// break between words; a figure (an amount, a date, the number of a document)
// and a state stand on one line and whole: on a card narrower than one of
// them, with large text, it is drawn smaller, never broken and never cut. The
// table keeps the same promise by measuring its columns
// (records_table_fit.dart).
import 'package:flutter/material.dart';

import '../../theme/app_spacing.dart';

/// [child], a figure or a state, whole on one line: as it is where there is room, smaller where there is less.
class WholeOnCard extends StatelessWidget {
  const WholeOnCard({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: child);
}

/// One thing a line of a card says.
@immutable
class CardPart {
  /// Words, which may take several lines.
  const CardPart.words(this.text) : whole = false;

  /// A figure, or a phrase about one, which takes one line.
  const CardPart.figure(this.text) : whole = true;

  final String text;
  final bool whole;
}

/// A line of a card that says [parts] one after the other; where they do not fit beside each other the next one starts a
/// line of its own, so a figure is never broken to fill one.
class RecordCardLine extends StatelessWidget {
  const RecordCardLine(this.parts, {super.key});

  final List<CardPart> parts;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: AppSpacing.xs,
    children: [
      for (final (i, part) in parts.indexed)
        if (Text(i < parts.length - 1 ? '${part.text} ·' : part.text) case final text)
          if (part.whole) WholeOnCard(child: text) else text,
    ],
  );
}

/// What stands at the end of a card, under each other: its amount and its state. It takes at most [room], so that what
/// names the card keeps the rest, and becomes smaller where it needs more.
class RecordCardEnd extends StatelessWidget {
  const RecordCardEnd({required this.children, super.key});

  // content-fit: a total and a state word beside the card's title
  static const double room = 160;

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: room),
    // with large text both together are also higher than the card: they shrink to it
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerEnd,
      child: ConstrainedBox(
        // a state this app does not know is said with the server's words, which may be long, and is cut here
        constraints: BoxConstraints(maxWidth: 2 * MediaQuery.textScalerOf(context).scale(room)),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: children),
      ),
    ),
  );
}
