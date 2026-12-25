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
    this.buttonOpens = false,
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

  /// Whether a tap on the words does what the [button] does. It is then for a finger and a mouse: the keyboard and a screen
  /// reader have the button, and do not meet the same thing twice.
  final bool buttonOpens;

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
      button: onTap == null || buttonOpens ? null : true,
      selected: open ? true : null,
      label: said,
      child: InkWell(
        onTap: onTap,
        canRequestFocus: !buttonOpens,
        excludeFromSemantics: buttonOpens,
        borderRadius: MeRadius.entryAll,
        child: Padding(
          padding: const EdgeInsets.all(MeSpace.s2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (from case final from?) ...[_When(from: from, to: to), const SizedBox(width: MeSpace.s2)],
              const SizedBox(width: MeSpace.s1 + MeSpace.s3),
              if (face case final face?) ...[face, const SizedBox(width: MeSpace.s3)],
              Expanded(child: _words(context)),
            ],
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: MeSpace.s2, vertical: MeSpace.hair / 2),
      child: _Ground(
        color: settled ? color : t.interactiveBorder,
        bar: open ? null : MeSpace.s2 + (from == null ? 0 : _When.widthIn(context) + MeSpace.s2),
        block: open ? TileShape(color: color, stands: settled) : null,
        child: button == null
            ? words
            : WordsAndButton(
                first: MeLayout.entryHeight,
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
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _least),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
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
      ),
    );
  }

  /// What the words of an entry of one line are centred in, so that they stand beside the middle of its face.
  static const double _least = MeLayout.entryHeight - 2 * MeSpace.s2;
}

/// A line of an entry that is a control: it says itself, also where the words of the entry are said in another way.
abstract interface class MeEntryControl implements Widget {}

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

  /// The room it takes, grown with the reader's letters.
  static double widthIn(BuildContext context) => MediaQuery.textScalerOf(context).scale(MeLayout.timeWidth);

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context), text = Theme.of(context).textTheme;
    return Container(
      width: widthIn(context),
      constraints: const BoxConstraints(minHeight: MeEntry._least),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(from, style: text.labelLarge?.copyWith(color: t.text)),
          if (to case final to?) Text(to, style: text.bodySmall?.copyWith(color: t.secondaryText)),
        ],
      ),
    );
  }
}

/// What an entry stands on: the calendar's [block] with the colour of its business along its edge, or nothing but the same
/// colour as a [bar] before its words, as tall as all there is of it.
class _Ground extends StatelessWidget {
  const _Ground({required this.color, required this.bar, required this.block, required this.child});

  final Color color;

  /// How far from its beginning the bar stands; null where there is a block.
  final double? bar;
  final Widget? block;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      // there in both, so that an entry keeps its state when it is opened
      Positioned.fill(child: block ?? const SizedBox.shrink()),
      PositionedDirectional(
        start: bar ?? 0,
        top: MeSpace.s2,
        bottom: MeSpace.s2,
        width: MeSpace.s1,
        child: bar == null
            ? const SizedBox.shrink()
            : DecoratedBox(decoration: ShapeDecoration(color: color, shape: const StadiumBorder())),
      ),
      Material(type: MaterialType.transparency, child: child),
    ],
  );
}
