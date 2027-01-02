// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One thing of a person's, drawn as the calendar draws a date: a line with a bar in the colour of its business, and a
// tinted block with the same colour along its edge for the one that is open or that leads. A date, a conversation, an
// invoice and a place are all entries, so the colour a person learnt in the calendar says the same thing everywhere: which
// business this is about. What is of no business wears Me's own accent.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:schedule_board/schedule_board.dart' show BoardLook, InkLine, LineInk, TileShape, WordsAndButton;

import '../../i18n/app_format.dart';
import '../../i18n/format_controller.dart';
import '../tap_room.dart';
import 'me_tokens.dart';

/// A day as the column of an entry says it, in a list without headings for its days: its number, and its month under it.
({String from, String to}) meDayColumn(AppFormat format, DateTime day) => (
  from: format.dates(DateShape.day).format(day),
  to: format.dates(DateShape.monthShort).format(day),
);

/// Where an entry stands.
enum MeStanding {
  settled,

  /// It is going on, and the person is there.
  here(Icons.check_circle_outline),

  /// It waits for an answer, the person's or a business's.
  waiting(Icons.hourglass_top_rounded),

  /// It lies behind them: a membership that ended.
  past,

  /// It was called off.
  over(Icons.block_rounded);

  const MeStanding([this.sign]);

  /// The sign beside its words, for whoever does not see the colour.
  final IconData? sign;

  /// Whether it stands, and wears the colour of its business.
  bool get stands => this == settled || this == here;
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
    this.titleLines,
    this.onTap,
  });

  final String title;

  /// How many lines [title] may take where the entry has a fixed height; null for as many as it needs.
  final int? titleLines;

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
    final t = MeTokens.of(context), color = hue ?? t.accent, stands = standing.stands;
    final button = this.button, from = this.from;
    final hours = from == null ? null : _When.widthOf(context, from);
    final words = Semantics(
      container: true,
      button: onTap == null || buttonOpens ? null : true,
      selected: open ? true : null,
      label: said,
      child: LineInk(
        onTap: onTap,
        canRequestFocus: !buttonOpens,
        excludeFromSemantics: buttonOpens,
        borderRadius: MeRadius.entryAll,
        child: TapField(
          child: Padding(
            padding: const EdgeInsets.all(MeSpace.s2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (from != null) ...[
                  SizedBox(width: hours, child: _When(from: from, to: to)),
                  const SizedBox(width: MeSpace.s2),
                ],
                const SizedBox(width: MeSpace.s1 + MeSpace.s3),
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
        color: stands ? color : t.interactiveBorder,
        bar: open ? null : MeSpace.s2 + (hours == null ? 0 : hours + MeSpace.s2),
        block: open ? TileShape(color: color, stands: stands) : null,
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
                  child: Text(
                    title,
                    maxLines: titleLines,
                    overflow: titleLines == null ? null : TextOverflow.ellipsis,
                    style: strong ? name?.meSelected : name,
                  ),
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

/// An act inside a line of an entry: as high as its words, and reached within a finger's room around them, which the entry
/// lends it.
class MeLineAct extends StatelessWidget implements MeEntryControl {
  const MeLineAct(this.label, {super.key, this.said, required this.onPressed});

  final String label;

  /// What a screen reader says for it, where the words alone do not tell which thing it is about.
  final String? said;
  final VoidCallback? onPressed;

  /// A button that takes no more room than its words.
  static final ButtonStyle bare = TextButton.styleFrom(
    minimumSize: Size.zero,
    padding: EdgeInsets.zero,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    visualDensity: VisualDensity.standard,
  );

  @override
  // recorder-key-exempt: the key of the act is on the whole of it
  Widget build(BuildContext context) => TapRoom(child: TextButton(style: bare, onPressed: onPressed, child: Text(label, semanticsLabel: said)));
}

/// What went wrong with an act on the thing of an entry, said in its lines, and the way to do it again.
class MeLineProblem extends StatelessWidget implements MeEntryControl {
  const MeLineProblem(this.text, {super.key, this.action, this.onAction});

  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    child: Wrap(
      spacing: MeSpace.s3,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(text, style: TextStyle(color: MeTokens.of(context).states.danger)),
        if (action case final action?) MeLineAct(action, onPressed: onAction),
      ],
    ),
  );
}

/// The words of an entry's state, with its sign: an hourglass while it waits, a tick while the person is there.
class MeStandingWords extends StatelessWidget {
  const MeStandingWords(this.text, {super.key, required this.standing});

  final String text;
  final MeStanding standing;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context), color = standing == MeStanding.here ? t.states.success : t.secondaryText;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: MeSpace.s1,
      children: [
        if (standing.sign case final sign?) Icon(sign, size: MeSpace.s4, color: color),
        Flexible(child: Text(text, style: TextStyle(color: color))),
      ],
    );
  }
}

class _When extends StatelessWidget {
  const _When({required this.from, this.to});

  final String from;
  final String? to;

  /// The room every hour of the reader's clock takes on one line, and [from] too where it is on another one. A column that
  /// holds a day is as wide: the bars of a page stand in one line. It is measured in steps, for AM and PM are not of one
  /// width.
  static double widthOf(BuildContext context, String from) {
    final clock = personalFormatOf(context), style = Theme.of(context).textTheme.labelLarge;
    final needed = [
      for (final text in [for (final hour in const [10, 22]) clock.wallTime(DateTime(2000, 1, 1, hour)), from])
        BoardLook.widthOf(context, style, [text]),
    ].fold<double>(0, math.max);
    return math.max(
      MediaQuery.textScalerOf(context).scale(MeLayout.timeWidth),
      (needed / MeSpace.s1).ceil() * MeSpace.s1,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context), text = Theme.of(context).textTheme;
    return ConstrainedBox(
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
      Material(type: MaterialType.transparency, child: InkLine(child: child)),
    ],
  );
}
