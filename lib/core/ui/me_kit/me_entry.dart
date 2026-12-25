// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One thing of a person's, drawn as the calendar draws a date: a line with a bar in the colour of its business, and a
// tinted block with the same colour along its edge for the one that is open or that leads. A date, a conversation, an
// invoice and a place are all entries, so the colour a person learnt in the calendar says the same thing everywhere: which
// business this is about. What is of no business wears Me's own accent.
import 'package:flutter/material.dart';
import 'package:schedule_board/schedule_board.dart' show TileShape, WordsAndButton;

import 'me_tokens.dart';

/// Where an entry stands.
enum MeStanding {
  settled,

  /// It waits for an answer, the person's or a business's.
  waiting(Icons.hourglass_top_rounded),

  /// It lies behind them: a membership that ended.
  past,

  /// It was called off.
  over(Icons.block_rounded);

  const MeStanding([this.sign]);

  /// The sign beside its words, for whoever does not see the colour.
  final IconData? sign;
}

class MeEntry extends StatelessWidget {
  const MeEntry({
    super.key,
    required this.title,
    this.hue,
    this.standing = MeStanding.settled,
    this.from,
    this.to,
    this.face,
    this.lines = const [],
    this.corner,
    this.button,
    this.open = false,
    this.strong = false,
    this.said,
    this.onTap,
  });

  final String title;

  /// The colour of its business; null for what is of no business.
  final Color? hue;
  final MeStanding standing;

  /// When it begins and ends, in the words of the person's own clock; an entry without a time has no room for one.
  final String? from;
  final String? to;

  /// A face, or a sign, before the words.
  final Widget? face;

  /// What is said under the title.
  final List<Widget> lines;

  /// At the end of the title's line: when it was, how many are unread.
  final Widget? corner;

  /// The one thing most people come for; it stands under the words where the line has no room for it.
  final Widget? button;

  /// Whether it is drawn as a block: the conversation being read, the next date of the day.
  final bool open;

  /// Whether it is new to the person.
  final bool strong;

  /// What a screen reader says for its title and its lines, where that is another order or another wording than is seen.
  final String? said;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context), color = hue ?? t.accent, settled = standing == MeStanding.settled;
    final button = this.button;
    final words = Semantics(
      container: true,
      button: onTap == null ? null : true,
      selected: open ? true : null,
      label: said,
      child: InkWell(
      onTap: onTap,
      borderRadius: MeRadius.entryAll,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: MeLayout.entryHeight),
        child: Padding(
          padding: const EdgeInsets.all(MeSpace.s2),
          child: Row(
            children: [
              if (from case final from?) ...[_When(from: from, to: to), const SizedBox(width: MeSpace.s2)],
              // the block has the colour along its edge
              MeBar(color: open ? MeTokens.none : (settled ? color : t.interactiveBorder)),
              const SizedBox(width: MeSpace.s3),
              if (face case final face?) ...[face, const SizedBox(width: MeSpace.s3)],
              Expanded(child: _words(context)),
            ],
          ),
        ),
      ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: MeSpace.s2, vertical: MeSpace.hair / 2),
      child: _Ground(
        color: color,
        stands: settled,
        shown: open,
        child: button == null
            ? words
            : WordsAndButton(
                words: words,
                button: Padding(padding: const EdgeInsetsDirectional.only(end: MeSpace.s2), child: button),
              ),
      ),
    );
  }

  Widget _words(BuildContext context) {
    final t = MeTokens.of(context), text = Theme.of(context).textTheme, corner = this.corner;
    final name = text.bodyLarge?.copyWith(
      color: standing == MeStanding.past ? t.secondaryText : t.text,
      decoration: standing == MeStanding.over ? TextDecoration.lineThrough : null,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: ExcludeSemantics(
                excluding: said != null,
                child: Text(title, style: strong ? name?.meSelected : name),
              ),
            ),
            if (corner != null) ...[const SizedBox(width: MeSpace.s2), corner],
          ],
        ),
        for (final line in lines)
          ExcludeSemantics(
            excluding: said != null && line is! MeEntryControl,
            child: DefaultTextStyle.merge(style: text.bodySmall?.copyWith(color: t.secondaryText), child: line),
          ),
      ],
    );
  }
}

/// A line of an entry that is a control: it says itself, also where the words of the entry are said in another way.
abstract interface class MeEntryControl implements Widget {}

/// The bar before an entry: the colour of its business, as in the calendar's list.
class MeBar extends StatelessWidget {
  const MeBar({super.key, required this.color});

  final Color color;

  /// As tall as the title and one line under it.
  static const double _height = 36;

  @override
  Widget build(BuildContext context) => Container(
    width: MeSpace.s1,
    height: _height,
    decoration: ShapeDecoration(color: color, shape: const StadiumBorder()),
  );
}

/// The words of an entry's state, with its sign: an hourglass while it waits.
class MeStandingWords extends StatelessWidget {
  const MeStandingWords(this.text, {super.key, required this.standing});

  final String text;
  final MeStanding standing;

  @override
  Widget build(BuildContext context) => Row(
    spacing: MeSpace.s1,
    children: [
      if (standing.sign case final sign?)
        Icon(sign, size: MeSpace.s4, color: MeTokens.of(context).secondaryText),
      Flexible(child: Text(text)),
    ],
  );
}

class _When extends StatelessWidget {
  const _When({required this.from, this.to});

  final String from;
  final String? to;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context), text = Theme.of(context).textTheme;
    return SizedBox(
      width: MediaQuery.textScalerOf(context).scale(MeLayout.timeWidth),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(from, style: text.labelLarge?.copyWith(color: t.text)),
          if (to case final to?) Text(to, style: text.bodySmall?.copyWith(color: t.secondaryText)),
        ],
      ),
    );
  }
}

/// The ground of an entry: the calendar's block where it is [shown], nothing where the entry is a line.
class _Ground extends StatelessWidget {
  const _Ground({required this.color, required this.stands, required this.shown, required this.child});

  final Color color;
  final bool stands;
  final bool shown;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      // kept when it is not shown, so that an entry keeps its state when it is opened
      Positioned.fill(child: shown ? TileShape(color: color, stands: stands) : const SizedBox.shrink()),
      Material(type: MaterialType.transparency, child: child),
    ],
  );
}
